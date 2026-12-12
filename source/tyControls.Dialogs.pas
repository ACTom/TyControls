unit tyControls.Dialogs;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Graphics, Controls, Dialogs, Forms, LCLType,
  tyControls.Types, tyControls.Form, tyControls.Base, tyControls.Controller,
  tyControls.Button, tyControls.Panel,
  tyControls.TyLabel, tyControls.Edit, tyControls.Memo, tyControls.Painter,
  tyControls.ListBox, tyControls.SpinEdit, tyControls.Component, tyControls.StrConsts;

{ Right-aligns caption buttons in a bar: index 0 is the RIGHTMOST (primary), each successive
  button sits to its left, ASpacing apart, AMargin from the right edge. Pure. }
function TyDialogButtonBar(const ASizes: array of TSize; ABarWidth, AMargin, ASpacing: Integer): TTyRectArray;

type
  TMsgDlgBtnArray = array of TMsgDlgBtn;

function TyMsgButtonCaption(ABtn: TMsgDlgBtn): string;
function TyMsgButtonResult(ABtn: TMsgDlgBtn): TModalResult;
function TyMsgOrderedButtons(AButtons: TMsgDlgButtons): TMsgDlgBtnArray;
function TyMsgTypeSymbol(ADlgType: TMsgDlgType): string;
function TyMsgTypeCaption(ADlgType: TMsgDlgType): string;

type
  TTyDialog = class(TTyForm)
  private
    FTitle: TTyTitleBar;           // caption strip (close-only), created in CreateNew
    FButtonBar: TTyPanel;          // strip host for the buttons (transparent)
    FButtons: array of TTyButton;
    FDefaultResult, FCancelResult: TModalResult;
    FMsgSymbol: string;            // '' = no message icon (a plain TTyDialog draws nothing)
    FMsgType: TMsgDlgType;
    // Draw the message icon (semantic circle + centred symbol) in the icon column.
    // Guarded: no-op unless FMsgSymbol <> '' and the canvas is ready. GUI-only.
    procedure DrawMessageIcon;
    // A resizable, custom-frame (bsNone) window resizes via WM_NCHITTEST on the form's own
    // HWND, but a child control at the very bottom edge (the button bar) steals those
    // messages, so the bottom sizing border is dead. Expose it by leaving this many px of
    // form window below the button bar when Resizable (0 for a fixed dialog -> no change).
    function BottomGutter: Integer;
    // The height ONE dialog button wants under the live theme + density, and the strip that
    // has to contain it. Not constants -- see the implementation for why a literal cannot work.
    function ButtonHeight: Integer;
    function ButtonBarHeight: Integer;
    { #243: the button strip to the end of the Tab order. See InsertControl. }
    procedure ButtonsLastInTabOrder;
  protected
    { #243. The button strip is created in CreateNew, before a builder adds anything, and
      siblings are tabbed in the order they got their parent: the strip came BEFORE all the
      content. So Tab walked OK and Cancel first, and -- the LCL gives the focus of a form
      that names no ActiveControl to its first tab stop -- every dialog opened with the focus
      on its OK button instead of in its first field. Each control the dialog is given moves
      the strip back to the end, whenever it is added; a dialog an application builds on
      TTyDialog gets the same without doing anything. }
    procedure InsertControl(AControl: TControl; Index: Integer); override;
    { A dialog designed as a form: the TabOrder values of its .lfm are applied at the end of
      loading, and the strip, which is not in the file, is put after them. }
    procedure Loaded; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Paint; override;
    procedure LayoutContent; virtual;
    // Assign the controller to styleable descendants and repaint them.
    procedure ApplyControllerToChildren(AParent: TWinControl; AController: TTyCustomStyleController);
    property ButtonBar: TTyPanel read FButtonBar;
    { #248: how wide AControl has to be for what it shows -- a label's caption, a button's --
      and never less than ADesigned, the 96-PPI number its layout was drawn with. In device
      px. The designed numbers were chosen for the classic font; at modern density the font
      is larger and a translation is as long as it is, and a width that asks neither cuts
      the text off. Asked afresh on every call: the theme may have changed since the last. }
    function WidthToShow(AControl: TControl; ADesigned: Integer): Integer;
    { The same for a number box: how wide ABox has to be to show any number of ADigits
      digits whole, whichever digit its font draws widest, and never less than ADesigned. A
      box that is narrower scrolls the number under its left edge: 255 read as 55. }
    function WidthForDigits(ABox: TTySpinEdit; ADigits, ADesigned: Integer): Integer;
    procedure Resize; override;
    procedure TextChanged; override;   // keep the title bar caption in sync with the form caption
    procedure DoShow; override;        // fires for ShowModal + modeless Show: adopt the app's theme
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    { FTitle/FButtonBar are Owner-less (see CreateNew), so free them ourselves. }
    destructor Destroy; override;
    // Resolve the app's style controller (owner TTyForm, else Application.MainForm) and
    // apply it to this dialog + all its child controls, so a CreateNew dialog matches the
    // themed app instead of falling back to the built-in default. Called from DoShow;
    // public so headless tests can drive it without Show. No-op if none resolves.
    procedure ApplyOwnerController;
    // Test seam: identical to ApplyOwnerController, named for clarity at call sites.
    procedure ApplyControllerNow;
    function AddButton(const ACaption: string; AResult: TModalResult;
      ADefault: Boolean = False; ACancel: Boolean = False): TTyButton;
    procedure LayoutButtonBar;
    function ContentRect: TRect;
    { AContentW / AContentH are DEVICE px, like everything a builder measures. }
    procedure AutoSizeToContent(AContentW, AContentH: Integer);
    { A LOGICAL length in device px at this dialog's PPI.

      A dialog is laid out by CODE, from numbers written for 96 PPI -- TyDlgPad, the 88 px
      button, the 320 px edit -- and it is laid out AFTER its form was constructed, by which
      time LCL has taken the (still empty) form to the monitor's PPI. So no DPI pass ever
      sees those numbers: they have to be scaled where they are used. Every layout number
      in a dialog goes through here; a measured one (a caption, a control's own floor) is
      device px already and does not.

      For a dialog that builds itself INSIDE its constructor the form is still at 96 and
      this is the identity -- the pass that follows scales the finished layout, as it would
      a designed form's. Either way the same code is right. }
    function Px(ALogical: Integer): Integer;
    // Esc / programmatic cancel -> FCancelResult. (The title-bar X closes the
    // modal and returns mrCancel via LCL's default; it does not call this.)
    procedure CancelDialog;
    // Store the message-icon symbol + semantic type so Paint can draw it.
    procedure SetMessageIcon(const ASymbol: string; AType: TMsgDlgType);
    // Test/introspection seam onto the built buttons.
    function GetButtonCount: Integer;
    function GetButton(AIndex: Integer): TTyButton;
    property ButtonCount: Integer read GetButtonCount;
    property Buttons[AIndex: Integer]: TTyButton read GetButton;
  end;

{ Forward the LCL-parity events (OnShow/OnClose/OnCanClose) from a non-visual dialog
  wrapper onto the transient TTyForm it built. The form's base TForm fires OnShow (on
  first show), OnClose (on close, via CloseAction), and OnCloseQuery (the can-close gate)
  natively, so the wrapper just relays its own three handlers. Shared by every wrapper so
  the field-forward triple isn't repeated eleven times. AForm may be nil (no-op). }
procedure TyForwardDialogEvents(AForm: TCustomForm;
  AOnShow: TNotifyEvent; AOnClose: TCloseEvent; AOnCanClose: TCloseQueryEvent);
{ #179: the same, with ADialog -- the wrapper -- as the Sender the three handlers get, as LCL's
  dialogs pass themselves. The form's events go to a relay ADialog owns, so the form's own
  Sender never reaches the application. ADialog nil: as above. }
procedure TyForwardDialogEvents(ADialog: TComponent; AForm: TCustomForm;
  AOnShow: TNotifyEvent; AOnClose: TCloseEvent; AOnCanClose: TCloseQueryEvent);

{ Test/introspection helpers (construct-only seam). }
function TyDialogButtonCount(ADlg: TTyDialog): Integer;
function TyDialogButton(ADlg: TTyDialog; AIndex: Integer): TTyButton;
{ Build a message dialog WITHOUT showing it (the show is TyMessageDlg).
  ATitle overrides the type-derived window caption when non-empty. The default button -- the
  one Enter presses and the dialog opens on -- is the first of AButtons in the order they are
  shown from the right (TyMsgOrderedButtons). }
function TyBuildMessageDialog(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; const ATitle: string = ''): TTyDialog; overload;
{ #441: the same, with ADefaultButton the default button and the one the dialog opens on, as
  the DefaultButton of LCL's and VCL's MessageDlg. One that is not in AButtons is ignored: the
  default is then the first button, as above. }
function TyBuildMessageDialog(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons;
  ADefaultButton: TMsgDlgBtn; const ATitle: string = ''): TTyDialog; overload;
{ Globals — the primary API. }
procedure TyShowMessage(const AMsg: string);
function TyMessageDlg(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint = 0): TModalResult; overload;
{ #441: ADefaultButton is the default and focused button (see TyBuildMessageDialog). }
function TyMessageDlg(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint;
  ADefaultButton: TMsgDlgBtn): TModalResult; overload;
function TyMessageDlgPos(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint; X, Y: Integer): TModalResult; overload;
function TyMessageDlgPos(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint; X, Y: Integer;
  ADefaultButton: TMsgDlgBtn): TModalResult; overload;

type
  TTyCustomMessage = class(TTyComponent)
  private
    FTitle, FMsg: string;
    FDlgType: TMsgDlgType;
    FButtons: TMsgDlgButtons;
    FDefaultButton: TMsgDlgBtn;
    FDefaultButtonSet: Boolean;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
    function GetDefaultButton: TMsgDlgBtn;
    procedure SetDefaultButton(AValue: TMsgDlgBtn);
    function IsDefaultButtonStored: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    { The dialog Execute shows, built and not shown; the caller frees it. }
    function BuildForm: TTyDialog;
    function Execute: TModalResult;
    property Title: TCaption read FTitle write FTitle;
    property Msg: TCaption read FMsg write FMsg;
    property DlgType: TMsgDlgType read FDlgType write FDlgType default mtInformation;
    property Buttons: TMsgDlgButtons read FButtons write FButtons default [mbOK];
    { #441. The default button: the one Enter presses and the dialog opens on. Until it is
      set it reads as the button the dialog picks by itself -- the first of Buttons from the
      right (TyMsgOrderedButtons) -- and follows Buttons; a form file stores it only once it
      has been set. A button that is not in Buttons is ignored, and the first one is the
      default again. }
    property DefaultButton: TMsgDlgBtn read GetDefaultButton write SetDefaultButton
      stored IsDefaultButtonStored;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
  end;

  { TTyMessage publishes TTyCustomMessage's properties; everything lives in TTyCustomMessage. }
  TTyMessage = class(TTyCustomMessage)
  published
    property Version;
    property Title;
    property Msg;
    property DlgType;
    property Buttons;
    property DefaultButton;
    property OnShow;
    property OnClose;
    property OnCanClose;
  end;

{ Input dialog — construct-only builder returns the dialog + its edit (out param). }
function TyBuildInputDialog(const ACaption, APrompt, ADefault: string; out AEdit: TTyEdit): TTyDialog;
function TyInputResult(AEdit: TTyEdit; const ADefault: string; AResult: TModalResult): string;
function TyInputQuery(const ACaption, APrompt: string; var AValue: string): Boolean;
function TyInputBox(const ACaption, APrompt, ADefault: string): string;

type
  TTyCustomInputDialog = class(TTyComponent)
  private
    FCaption, FPrompt, FValue: string;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
  public
    function Execute: Boolean;
    property Caption: TCaption read FCaption write FCaption;
    property Prompt: TCaption read FPrompt write FPrompt;
    property Value: string read FValue write FValue;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
  end;

  { TTyInputDialog publishes TTyCustomInputDialog's properties; everything lives in TTyCustomInputDialog. }
  TTyInputDialog = class(TTyCustomInputDialog)
  published
    property Version;
    property Caption;
    property Prompt;
    property Value;
    property OnShow;
    property OnClose;
    property OnCanClose;
  end;

{ Password dialog — masked-edit delta on Input }
const TyDefaultPasswordChar = '●';
function TyBuildPasswordDialog(const ACaption, APrompt, APasswordChar: string; out AEdit: TTyEdit): TTyDialog;
function TyPasswordBox(const ACaption, APrompt: string): string;
function TyPasswordQuery(const ACaption, APrompt: string; var AValue: string): Boolean;

type
  TTyCustomPasswordDialog = class(TTyComponent)
  private
    FCaption, FPrompt, FValue, FPasswordChar: string;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
  public
    constructor Create(AOwner: TComponent); override;
    function Execute: Boolean;
    property Caption: TCaption read FCaption write FCaption;
    property Prompt: TCaption read FPrompt write FPrompt;
    property Value: string read FValue write FValue;
    property PasswordChar: string read FPasswordChar write FPasswordChar;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
  end;

  { TTyPasswordDialog publishes TTyCustomPasswordDialog's properties; everything lives in TTyCustomPasswordDialog. }
  TTyPasswordDialog = class(TTyCustomPasswordDialog)
  published
    property Version;
    property Caption;
    property Prompt;
    property Value;
    property PasswordChar;
    property OnShow;
    property OnClose;
    property OnCanClose;
  end;

{ Text dialog — resizable multi-line memo input }

type
  TTyTextDialogForm = class(TTyDialog)
  private
    FMemo: TTyMemo;
    FPromptBottom: Integer;   // y where the memo starts (below the prompt)
  protected
    procedure LayoutContent; override;
  public
    property Memo: TTyMemo read FMemo;
  end;

function TyBuildTextDialog(const ACaption, APrompt, ADefault: string; out AMemo: TTyMemo): TTyTextDialogForm;
function TyTextQuery(const ACaption, APrompt: string; var AValue: string): Boolean;

type
  TTyCustomTextDialog = class(TTyComponent)
  private
    FCaption, FPrompt, FValue: string;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
  public
    function Execute: Boolean;
    property Caption: TCaption read FCaption write FCaption;
    property Prompt: TCaption read FPrompt write FPrompt;
    property Value: string read FValue write FValue;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
  end;

  { TTyTextDialog publishes TTyCustomTextDialog's properties; everything lives in TTyCustomTextDialog. }
  TTyTextDialog = class(TTyCustomTextDialog)
  published
    property Version;
    property Caption;
    property Prompt;
    property Value;
    property OnShow;
    property OnClose;
    property OnCanClose;
  end;

{ Shared layout constants — exported so sub-units (e.g. SelectPath) can
  reference them without hard-coding the same literals. }
const
  TyDlgPad   = 16;   // content padding
  TyDlgEditW = 320;  // default single-line input width
  TyDlgEditH = 30;

{ Place one row of a hand-laid-out dialog and answer where the NEXT row starts.

  The stride is read back off the control AFTER placing it, never taken from the literal the
  caller asked for. LCL enforces Constraints.MinHeight inside SetBounds, so a literal height is
  only a REQUEST while a literal stride is an absolute: let the theme grow the control -- a
  bigger font, roomier padding, modern density -- and the row outgrows a stride that did not
  move, so the next row lands on top of it. Reading the control back is the only stride that
  cannot drift from what actually gets painted.

  AH is a floor, not the answer; pass 0 to take whatever the control wants. TyRunItem is the
  same contract along x, for a horizontal run such as a nav-button cluster. }
function TyStackRow(AControl: TControl; AX, AY, AW, AH, AGap: Integer): Integer;
function TyRunItem(AControl: TControl; AX, AY, AW, AH, AGap: Integer): Integer;

{ Select-value dialog — single-select listbox; double-click a row confirms. }
function TyBuildSelectValueDialog(const ACaption, APrompt: string; AItems: TStrings;
  AInitialIndex: Integer; out AList: TTyListBox): TTyDialog;
function TySelectValueResult(AList: TTyListBox; AInitialIndex: Integer;
  AResult: TModalResult): Integer;
function TySelectValue(const ACaption, APrompt: string; AItems: TStrings;
  var AIndex: Integer): Boolean;

{ TTySelectValueForm is the concrete form used by TyBuildSelectValueDialog.
  It is declared in the interface only so the dbl-click method can be a proper
  method pointer (TNotifyEvent requires "of object"). Callers hold a TTyDialog. }
type
  TTySelectValueForm = class(TTyDialog)
  private
    FList: TTyListBox;
    procedure ListDblClick(Sender: TObject);
  public
    { #179: OK -- the button or Enter -- closes on a chosen row only; with none it returned
      True and index -1. }
    function CloseQuery: Boolean; override;
  end;

type
  TTyCustomSelectValueDialog = class(TTyComponent)
  private
    FCaption, FPrompt: string;
    FItems: TStrings;
    FItemIndex: Integer;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
    procedure SetItems(AValue: TStrings);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function Execute: Boolean;
    function SelectedText: string;
    property Caption: TCaption read FCaption write FCaption;
    property Prompt: TCaption read FPrompt write FPrompt;
    property Items: TStrings read FItems write SetItems;
    property ItemIndex: Integer read FItemIndex write FItemIndex default -1;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
  end;

  { TTySelectValueDialog publishes TTyCustomSelectValueDialog's properties; everything lives in TTyCustomSelectValueDialog. }
  TTySelectValueDialog = class(TTyCustomSelectValueDialog)
  published
    property Version;
    property Caption;
    property Prompt;
    property Items;
    property ItemIndex;
    property OnShow;
    property OnClose;
    property OnCanClose;
  end;

implementation

{ The CLASSIC dialog-button box, kept as a FLOOR rather than as the answer: ButtonHeight
  raises it for modern density and for a theme whose own padding wants more, so a classic
  dialog under a lean theme still lands on exactly these numbers, byte-identical. }
const
  cDlgBtnW       = 88;
  cDlgBtnH       = 30;
  cDlgBarPadV    = 7;    // (44 - 30) / 2 -- the strip's breathing room above and below
  cDlgBarMargin  = 12;   // strip edge -> outermost button
  cDlgBarSpacing = 8;    // between buttons

function TyStackRow(AControl: TControl; AX, AY, AW, AH, AGap: Integer): Integer;
begin
  AControl.SetBounds(AX, AY, AW, AH);
  Result := AControl.Top + AControl.Height + AGap;   { the control's REAL height, not AH }
end;

function TyRunItem(AControl: TControl; AX, AY, AW, AH, AGap: Integer): Integer;
begin
  { #241: a button in the run is never under its comfortable height -- what SetBounds used
    to lift it to while that height was its floor. }
  if TyComfortableHeight(AControl) > AH then AH := TyComfortableHeight(AControl);
  AControl.SetBounds(AX, AY, AW, AH);
  Result := AControl.Left + AControl.Width + AGap;   { the control's REAL width, not AW }
end;

function TyDialogButtonBar(const ASizes: array of TSize; ABarWidth, AMargin, ASpacing: Integer): TTyRectArray;
var
  i, x: Integer;
begin
  SetLength(Result, Length(ASizes));
  x := ABarWidth - AMargin;                 // right edge of the next (rightmost-first) button
  for i := 0 to High(ASizes) do
  begin
    Result[i].Right := x;
    Result[i].Left := x - ASizes[i].cx;
    Result[i].Top := 0;
    Result[i].Bottom := ASizes[i].cy;
    x := Result[i].Left - ASpacing;
  end;
end;


function TyMsgButtonCaption(ABtn: TMsgDlgBtn): string;
begin
  case ABtn of
    mbYes:     Result := rsMsgBtnYes;
    mbNo:      Result := rsMsgBtnNo;
    mbOK:      Result := rsMsgBtnOK;
    mbCancel:  Result := rsMsgBtnCancel;
    mbAbort:   Result := rsMsgBtnAbort;
    mbRetry:   Result := rsMsgBtnRetry;
    mbIgnore:  Result := rsMsgBtnIgnore;
    mbAll:     Result := rsMsgBtnAll;
    mbNoToAll: Result := rsMsgBtnNoToAll;
    mbYesToAll:Result := rsMsgBtnYesToAll;
    mbHelp:    Result := rsMsgBtnHelp;
    mbClose:   Result := rsMsgBtnClose;
  else Result := '';
  end;
end;

function TyMsgButtonResult(ABtn: TMsgDlgBtn): TModalResult;
begin
  case ABtn of
    mbYes:     Result := mrYes;
    mbNo:      Result := mrNo;
    mbOK:      Result := mrOK;
    mbCancel:  Result := mrCancel;
    mbAbort:   Result := mrAbort;
    mbRetry:   Result := mrRetry;
    mbIgnore:  Result := mrIgnore;
    mbAll:     Result := mrAll;
    mbNoToAll: Result := mrNoToAll;
    mbYesToAll:Result := mrYesToAll;
    mbClose:   Result := mrClose;
    mbHelp:    Result := 0;
  else Result := mrNone;
  end;
end;

function TyMsgOrderedButtons(AButtons: TMsgDlgButtons): TMsgDlgBtnArray;
const
  ORDER: array[0..11] of TMsgDlgBtn = (
    mbYes, mbYesToAll, mbNo, mbNoToAll, mbAll, mbOK,
    mbRetry, mbIgnore, mbAbort, mbCancel, mbClose, mbHelp);
var
  b: TMsgDlgBtn;
  n: Integer;
begin
  if AButtons = [] then
  begin
    SetLength(Result, 1);
    Result[0] := mbOK;
    Exit;
  end;
  SetLength(Result, 0);
  n := 0;
  for b in ORDER do
    if b in AButtons then
    begin
      SetLength(Result, n + 1);
      Result[n] := b;
      Inc(n);
    end;
end;

function TyMsgTypeSymbol(ADlgType: TMsgDlgType): string;
begin
  case ADlgType of
    mtWarning:      Result := '!';
    mtError:        Result := #$C3#$97; // × (U+00D7, UTF-8 bytes C3 97)
    mtConfirmation: Result := '?';
    mtInformation:  Result := 'i';
  else Result := '';
  end;
end;

function TyMsgTypeCaption(ADlgType: TMsgDlgType): string;
begin
  case ADlgType of
    mtWarning:      Result := rsMsgTypeWarning;
    mtError:        Result := rsMsgTypeError;
    mtConfirmation: Result := rsMsgTypeConfirm;
    mtInformation:  Result := rsMsgTypeInformation;
  else Result := '';
  end;
end;

{ TTyDialog }

destructor TTyDialog.Destroy;
begin
  { Owner-less (CreateNew) -> nothing auto-frees these. Release them BEFORE inherited: freeing FTitle
    fires the FreeNotification that SetTitleBar registered, which nils the inherited FTitleBar, so the
    base destructor no longer touches a dangling bar. }
  FreeAndNil(FTitle);
  FreeAndNil(FButtonBar);
  inherited Destroy;
end;

constructor TTyDialog.CreateNew(AOwner: TComponent; Num: Integer);
begin
  inherited CreateNew(AOwner, Num);
  BorderIcons := [biSystemMenu];      // close only (P1 chrome)
  Resizable := False;
  Position := poMainFormCenter;
  KeyPreview := True;
  FDefaultResult := mrNone; FCancelResult := mrCancel;
  // A TTyForm is born chrome-less: the title bar is an associable property (Form.Menu
  // pattern), so create + associate one here or GetTitleHeight stays 0 and the dialog
  // renders with no caption strip / close button. Assigning it via the TitleBar property
  // routes through SetTitleBar, which wires the chrome engine + caption buttons; because
  // BorderIcons = [biSystemMenu] is already set, SyncCaptionButtons yields close-only.
  { Owner = NIL, deliberately. Owned by the dialog, these code-created controls satisfy
    TCustomForm.GetChildren's "Owner = Root" test, so the DESIGNER writes them into the .lfm — and the
    running app then fails to stream them back ("Class TTyPanel not found", since these classes are
    not RegisterClass'd) or, once registered, builds a SECOND title bar and button bar on top of the
    ones CreateNew just made. Owner-less keeps them internal: never streamed, never in the Object
    Inspector. Destroy frees them. }
  FTitle := TTyTitleBar.Create(nil);
  FTitle.Parent := Self;
  FTitle.Align := alTop;              // dock as the top caption strip
  FTitle.Caption := Caption;          // seed (usually '' here; builders set Caption later)
  TitleBar := FTitle;                 // -> SetTitleBar: engine + close-button wiring
  { The bar is born at its LOGICAL height, and whatever a builder places below it is placed
    against the height it has. In a scaled application this form is still at 96 PPI here, so
    this is the identity and LCL's pass takes the bar to the monitor's PPI with the rest. In
    one that is not scaled the form is at the screen's PPI from the start and no pass ever
    comes -- but ApplyChromeTheme does, at show time, and grew the bar over content that had
    been laid out under a 32 px one. }
  FTitle.Height := Px(FTitle.Height);
  FButtonBar := TTyPanel.Create(nil);
  FButtonBar.Parent := Self;
  FButtonBar.Align := alBottom;
  FButtonBar.Height := ButtonBarHeight;   // re-derived on every layout; see ButtonHeight
  FButtonBar.StyleClass := 'ghost';   // transparent-ish; refine in theming
end;

procedure TTyDialog.ButtonsLastInTabOrder;
begin
  { High(TTabOrder) is "past the last": the LCL clamps it to the last place there is. }
  if (FButtonBar <> nil) and (FButtonBar.Parent = Self) then
    FButtonBar.TabOrder := High(TTabOrder);
end;

procedure TTyDialog.InsertControl(AControl: TControl; Index: Integer);
begin
  inherited InsertControl(AControl, Index);
  if (AControl <> FButtonBar) and (AControl is TWinControl) then
    ButtonsLastInTabOrder;
end;

procedure TTyDialog.Loaded;
begin
  inherited Loaded;
  ButtonsLastInTabOrder;
end;

procedure TTyDialog.TextChanged;
begin
  inherited TextChanged;
  // TControl.TextChanged fires on any Caption/Text change; mirror it onto the bar so a
  // builder's `Result.Caption := ACaption` shows up as the window caption.
  if FTitle <> nil then FTitle.Caption := Caption;
end;

procedure TTyDialog.ApplyControllerToChildren(AParent: TWinControl; AController: TTyCustomStyleController);
var i: Integer; c: TControl;
begin
  if (AParent = nil) or (AController = nil) then Exit;
  for i := 0 to AParent.ControlCount - 1 do
  begin
    c := AParent.Controls[i];
    // The two Ty base classes both publish Controller but share no common ancestor that
    // exposes it, so test each separately (mirrors tyControls.Design.pas).
    if c is TTyCustomControl then
    begin
      if TTyCustomControl(c).Controller <> AController then
        TTyCustomControl(c).Controller := AController;
    end
    else if c is TTyGraphicControl then
    begin
      if TTyGraphicControl(c).Controller <> AController then
        TTyGraphicControl(c).Controller := AController;
    end;
    c.Invalidate;
    if c is TWinControl then
      ApplyControllerToChildren(TWinControl(c), AController);   // recurse into windowed children
  end;
end;

procedure TTyDialog.ApplyOwnerController;
var c: TTyCustomStyleController; mf: TCustomForm; hBefore: Integer;
begin
  // Prefer the owner's controller (the form that spawned this dialog); else the app's
  // main form. A CreateNew dialog has Controller = nil, so without this it falls back to
  // the built-in TyDefaultController singleton — which the app never themes — and the
  // dialog renders in the default theme instead of the app's.
  c := nil;
  if (Owner is TTyForm) and (TTyForm(Owner).Controller <> nil) then
    c := TTyForm(Owner).Controller
  else
  begin
    mf := Application.MainForm;
    if (mf is TTyForm) and (TTyForm(mf).Controller <> nil) then
      c := TTyForm(mf).Controller;
  end;
  if c = nil then c := Controller;           // keep an explicitly themed stand-alone dialog coherent
  if c = nil then Exit;
  if Controller <> c then Controller := c;   // themes the form bg + chrome (title bar) via SetController
  ApplyControllerToChildren(Self, c);          // then recurse the body controls
  { The dialog was BUILT before it knew this controller, so its strip was sized against the
    default one. Adopting a controller can change the density or the theme's padding, i.e. the
    button height -- so re-settle the strip and grow the WINDOW by the difference. Growing the
    strip alone would eat the content, which ContentRect measures against it. }
  if FButtonBar <> nil then
  begin
    hBefore := FButtonBar.Height;
    LayoutButtonBar;
    if FButtonBar.Height <> hBefore then
      ClientHeight := ClientHeight + (FButtonBar.Height - hBefore);
  end;
  Invalidate;
end;

procedure TTyDialog.ApplyControllerNow;
begin
  ApplyOwnerController;
end;

procedure TTyDialog.DoShow;
begin
  ApplyOwnerController;   // adopt the app's theme before the window first paints
  inherited DoShow;
end;

function TTyDialog.AddButton(const ACaption: string; AResult: TModalResult;
  ADefault, ACancel: Boolean): TTyButton;
begin
  Result := TTyButton.Create(Self);
  Result.Parent := FButtonBar;
  Result.Caption := ACaption;
  // TTyButton.Click sets the host form's ModalResult via GetParentForm (a pure
  // Parent-chain walk, no handle needed) — reuse it instead of a Tag+OnClick shim.
  Result.ModalResult := AResult;
  SetLength(FButtons, Length(FButtons) + 1); FButtons[High(FButtons)] := Result;
  if ADefault then FDefaultResult := AResult;
  if ACancel then FCancelResult := AResult;
  { #179: the form's DefaultControl and CancelControl, so Enter reaches the default button
    the way LCL gives it one -- after the focused control has had it (see KeyDown). }
  Result.Default := ADefault;
  Result.Cancel := ACancel;
  LayoutButtonBar;
end;

function TTyDialog.WidthToShow(AControl: TControl; ADesigned: Integer): Integer;
var
  w, h: Integer;
begin
  w := 0;
  h := 0;
  AControl.InvalidatePreferredSize;   { LCL keeps the last answer; flags only, nothing moves }
  AControl.GetPreferredSize(w, h, True);
  Result := Px(ADesigned);
  if w > Result then Result := w;
end;

type
  TNumberBoxAccess = class(TTySpinEdit);

function TTyDialog.WidthForDigits(ABox: TTySpinEdit; ADigits, ADesigned: Integer): Integer;
var
  d: Char;
  w: Integer;
begin
  Result := Px(ADesigned);
  for d := '0' to '9' do
  begin
    w := TNumberBoxAccess(ABox).FieldWidthFor(StringOfChar(d, ADigits));
    if w > Result then Result := w;
  end;
end;

function TTyDialog.Px(ALogical: Integer): Integer;
var
  ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(ALogical, ppi, 96);
end;

{ The height one dialog button wants RIGHT NOW. Three inputs, largest wins:

    - cDlgBtnH, the classic box, so classic density under a lean theme is unchanged;
    - the density pack's --control-height, so a modern-density dialog's buttons match every
      other control in the app instead of staying classic-sized (30 vs 38);
    - each button's OWN Constraints.MinHeight, which TTyButton derives from the theme's
      padding plus the measured caption (Button.pas, DoUpdateSizeConstraints).

  That third input is why a literal can never work here: LCL ENFORCES a control's constraint
  whatever we pass to SetBounds. Forcing 30 did not keep the button 30 -- it centred it as if
  it were 30 while LCL drew it taller, so a roomy skin (aero) at modern density hung the
  button out of the bottom of the strip. Asking the button is the only honest input.

  The first two are LOGICAL px and go through Px; the third is the button's own floor, which
  it derived at its own PPI -- device px already. }
function TTyDialog.ButtonHeight: Integer;
var i: Integer;
begin
  Result := Px(TyDensityHeight(Controller, cDlgBtnH));   // nil Controller -> the default one
  for i := 0 to High(FButtons) do
    if FButtons[i].Visible and (FButtons[i].ComfortableHeight > Result) then
      Result := FButtons[i].ComfortableHeight;   // #241: not the floor, which is lower
end;

function TTyDialog.ButtonBarHeight: Integer;
begin
  Result := ButtonHeight + 2 * Px(cDlgBarPadV);
end;

procedure TTyDialog.LayoutButtonBar;
var
  sizes: array of TSize;
  rects: TTyRectArray;
  shown: array of TTyButton;
  i, n, y, h, w: Integer;
begin
  if Length(FButtons) = 0 then Exit;
  h := ButtonHeight;
  { The strip grows with what it has to hold. Guarded because assigning the height runs the
    form's align pass, which comes back through Resize -> here. }
  if FButtonBar.Height <> h + 2 * Px(cDlgBarPadV) then
    FButtonBar.Height := h + 2 * Px(cDlgBarPadV);
  { Only the buttons that are showing take a slot: a dialog may keep a button it shows on some
    runs only (the find dialog's Help, for one), and a hidden one must not leave a hole. }
  shown := nil;
  SetLength(shown, Length(FButtons));
  n := 0;
  for i := 0 to High(FButtons) do
    if FButtons[i].Visible then
    begin
      shown[n] := FButtons[i];
      Inc(n);
    end;
  if n = 0 then Exit;
  sizes := nil;
  SetLength(sizes, n);
  for i := 0 to n - 1 do
  begin
    { Width has the same three inputs; a long caption under a big font wants more than 88. }
    w := Px(cDlgBtnW);
    if shown[i].Constraints.MinWidth > w then w := shown[i].Constraints.MinWidth;
    sizes[i] := Size(w, h);
  end;
  rects := TyDialogButtonBar(sizes, FButtonBar.ClientWidth, Px(cDlgBarMargin),
    Px(cDlgBarSpacing));
  y := (FButtonBar.ClientHeight - h) div 2;
  for i := 0 to n - 1 do
    shown[i].SetBounds(rects[i].Left, y, rects[i].Right - rects[i].Left, h);
end;

function TTyDialog.BottomGutter: Integer;
begin
  if Resizable then Result := Px(2) else Result := 0;
end;

function TTyDialog.ContentRect: TRect;
begin
  Result := ClientRect;
  Inc(Result.Top, TitleHeight);
  Dec(Result.Bottom, FButtonBar.Height + BottomGutter);   { keep content above the pushed-up bar }
end;

procedure TTyDialog.AutoSizeToContent(AContentW, AContentH: Integer);
var totalBtn, i, w: Integer;
begin
  { Settle the strip FIRST: its height feeds ClientHeight below and the buttons' real widths
    feed the minimum window width -- both used to be computed from the literals the layout no
    longer uses, so a taller/wider button would have been sized out of the window. }
  LayoutButtonBar;
  totalBtn := Px(cDlgBarMargin);
  for i := 0 to High(FButtons) do
    if FButtons[i].Visible then
      totalBtn := totalBtn + FButtons[i].Width + Px(cDlgBarSpacing);
  w := AContentW; if totalBtn > w then w := totalBtn;
  ClientWidth := w + Px(32);
  ClientHeight := TitleHeight + AContentH + FButtonBar.Height + BottomGutter + Px(16);
  LayoutButtonBar;   // re-place the buttons in the final width
end;

procedure TTyDialog.CancelDialog;
begin
  // Esc / programmatic cancel -> FCancelResult. (The title-bar X closes the modal
  // and returns mrCancel via LCL's default; it does not route through here.)
  ModalResult := FCancelResult;
end;

procedure TTyDialog.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { #179: Enter is not taken here. KeyPreview put it ahead of the focused control, so the memo
    of TyTextQuery could not get a new line, Enter on a focused No or Cancel returned the
    default button's result, and the open dialog's Enter on a folder accepted the old name.
    The default button is the form's DefaultControl (AddButton): LCL hands it an Enter the
    focused control leaves alone, and a focused button takes its own. }
  if Key = 27 then begin CancelDialog; Key := 0; Exit; end;
  inherited KeyDown(Key, Shift);
end;

function TTyDialog.GetButtonCount: Integer;
begin Result := Length(FButtons); end;

function TTyDialog.GetButton(AIndex: Integer): TTyButton;
begin
  if (AIndex < 0) or (AIndex > High(FButtons)) then
    raise EListError.CreateFmt('TTyDialog.Buttons index out of range: %d', [AIndex]);
  Result := FButtons[AIndex];
end;

procedure TTyDialog.SetMessageIcon(const ASymbol: string; AType: TMsgDlgType);
begin
  FMsgSymbol := ASymbol;
  FMsgType := AType;
end;

procedure TTyDialog.DrawMessageIcon;
{ Semantic circle + centred symbol in the icon column (left of the message label).
  Guarded: no-op unless a symbol is set and a canvas is available. Fixed semantic
  colours are sanctioned for S1 (a --error/--warning/--info token pass is deferred). }
var
  P: TTyPainter;
  fill: TTyFill;
  d, cx, cy: Integer;
  circle: TRect;
begin
  if FMsgSymbol = '' then Exit;                 // plain dialog -> nothing to draw
  if (Canvas = nil) or (not HandleAllocated) then Exit;   // crash-safe: no canvas yet
  fill := Default(TTyFill);
  fill.Kind := tfkSolid;
  case FMsgType of
    mtError:   fill.Color := TyRGB(229, 57, 53);    // #E53935 red
    mtWarning: fill.Color := TyRGB(255, 140, 0);    // #FF8C00 amber
  else
    fill.Color := TyRGB(0, 112, 192);               // #0070C0 blue (info / confirm)
  end;
  d := Px(28);                                      // ~28px circle
  cx := Px(14);                                     // icon column left
  cy := TitleHeight + Px(12);                       // aligns with the label top
  circle := Rect(cx, cy, cx + d, cy + d);
  P := TTyPainter.Create;
  try
    P.BeginPaint(Canvas, ClientRect, Font.PixelsPerInch);
    // Circle = square with a half-side radius. The RADIUS is logical: the painter scales it.
    P.FillBackground(circle, fill, TyUniformCorners(28 div 2));
    // Symbol centred in white (contrast against every semantic colour above).
    P.DrawText(circle, FMsgSymbol, Font.Name, 14, 700, TyRGB(255, 255, 255),
      taCenter, tlCenter, False, 0, False);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyDialog.Paint;
begin
  inherited Paint;
  DrawMessageIcon;
end;

procedure TTyDialog.LayoutContent;
begin
  // default: fixed-size dialogs position content once at build time; nothing to reflow.
end;

procedure TTyDialog.Resize;
var
  g: Integer;
begin
  inherited Resize;
  if FButtonBar <> nil then
  begin
    { Leave the bottom sizing border below the button bar on a resizable dialog. Guarded
      so re-setting the same value does not re-enter Resize. }
    g := BottomGutter;
    if FButtonBar.BorderSpacing.Bottom <> g then
      FButtonBar.BorderSpacing.Bottom := g;
    LayoutButtonBar;
  end;
  LayoutContent;
end;

{ Free functions / globals }

type
  { #179: what the form's three events reach, to hand them on with the wrapper as Sender. }
  TTyDialogEventRelay = class(TComponent)
  public
    Dialog: TComponent;
    OnShow: TNotifyEvent;
    OnClose: TCloseEvent;
    OnCanClose: TCloseQueryEvent;
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  end;

procedure TTyDialogEventRelay.FormShow(Sender: TObject);
begin
  if Assigned(OnShow) then OnShow(Dialog);
end;

procedure TTyDialogEventRelay.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  if Assigned(OnClose) then OnClose(Dialog, CloseAction);
end;

procedure TTyDialogEventRelay.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if Assigned(OnCanClose) then OnCanClose(Dialog, CanClose);
end;

procedure TyForwardDialogEvents(ADialog: TComponent; AForm: TCustomForm;
  AOnShow: TNotifyEvent; AOnClose: TCloseEvent; AOnCanClose: TCloseQueryEvent);
var
  relay: TTyDialogEventRelay;
  i: Integer;
begin
  if AForm = nil then Exit;
  if ADialog = nil then
  begin
    TyForwardDialogEvents(AForm, AOnShow, AOnClose, AOnCanClose);
    Exit;
  end;
  { One relay per wrapper, kept: a wrapper that builds a fresh form for every Execute finds it
    again. Owned by the wrapper, not by its form: a component the form owned would be written
    by the designer with it. }
  relay := nil;
  for i := 0 to ADialog.ComponentCount - 1 do
    if ADialog.Components[i] is TTyDialogEventRelay then
      relay := TTyDialogEventRelay(ADialog.Components[i]);
  if relay = nil then relay := TTyDialogEventRelay.Create(ADialog);
  relay.Dialog := ADialog;
  relay.OnShow := AOnShow;
  relay.OnClose := AOnClose;
  relay.OnCanClose := AOnCanClose;
  if Assigned(AOnShow) then AForm.OnShow := @relay.FormShow else AForm.OnShow := nil;
  if Assigned(AOnClose) then AForm.OnClose := @relay.FormClose else AForm.OnClose := nil;
  if Assigned(AOnCanClose) then AForm.OnCloseQuery := @relay.FormCloseQuery
  else AForm.OnCloseQuery := nil;
end;

procedure TyForwardDialogEvents(AForm: TCustomForm;
  AOnShow: TNotifyEvent; AOnClose: TCloseEvent; AOnCanClose: TCloseQueryEvent);
begin
  if AForm = nil then Exit;
  AForm.OnShow := AOnShow;
  AForm.OnClose := AOnClose;
  AForm.OnCloseQuery := AOnCanClose;
end;

function TyDialogButtonCount(ADlg: TTyDialog): Integer;
begin Result := ADlg.ButtonCount; end;

function TyDialogButton(ADlg: TTyDialog; AIndex: Integer): TTyButton;
begin Result := ADlg.Buttons[AIndex]; end;

{ Text metrics for the message body. The label sits right of the icon column, wraps, and the
  dialog is sized to the MEASURED text — never to a fixed box. It used to be pinned to 260x40
  (i.e. exactly two lines), so a third line, or one long unbroken run, was simply cut off. }
const
  cMsgIconCol  = 56;    // x of the text column: the icon lives to its left
  cMsgIconH    = 56;    // the icon column's own height — the content is never shorter
  cMsgTextMinW = 260;   // a short message keeps the familiar narrow dialog
  cMsgTextMaxW = 520;   // ...a long one widens to here BEFORE growing tall, so a paragraph
                        // does not become a 40-line ribbon
  cMsgTextMaxH = 420;   // and then stops growing: past this the dialog would outgrow a small
                        // screen. (Wrapped text cannot scroll here; see the note below.)

{ The one builder behind both TyBuildMessageDialog overloads. AHasDefault False: the first
  button is the default, as it always was, and nothing else is touched. }
function BuildMessageDialog(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons;
  AHasDefault: Boolean; ADefaultButton: TMsgDlgBtn; const ATitle: string): TTyDialog;
var
  lbl: TTyLabel; ordered: TMsgDlgBtnArray; i, defAt: Integer; def: TMsgDlgBtn;
  ppi, textW, textH, mw, mh, contentH: Integer;
begin
  Result := TTyDialog.CreateNew(Application);
  // Explicit title wins; otherwise the human-readable type caption (i18n in Task 6).
  if ATitle <> '' then Result.Caption := ATitle
  else Result.Caption := TyMsgTypeCaption(ADlgType);
  ordered := TyMsgOrderedButtons(AButtons);
  lbl := TTyLabel.Create(Result);
  lbl.Parent := Result;
  lbl.Caption := AMsg;
  lbl.WordWrap := True;
  // Measure at the narrow width first; widen only if that would make it tall. MeasureCaption
  // honours WordWrap at the width we hand it, so this is the text's REAL wrapped size.
  ppi := Result.Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  // Wrap at the WIDEST column we allow, and see how wide the text actually turned out: mw is
  // the widest resulting line. That one measure gives the natural column for any message —
  // no px threshold, which would mean different things at 96 and 144 dpi.
  lbl.MeasureCaption(ppi, Result.Px(cMsgTextMaxW), mw, mh);
  textW := mw;
  if textW < Result.Px(cMsgTextMinW) then textW := Result.Px(cMsgTextMinW);   // a one-liner keeps the familiar dialog
  if textW > Result.Px(cMsgTextMaxW) then textW := Result.Px(cMsgTextMaxW);
  // Re-measure AT the chosen column: the wrap points move with the width, so the height is
  // not proportional and cannot be derived from the first measure.
  lbl.MeasureCaption(ppi, textW, mw, mh);
  textH := mh;
  if textH > Result.Px(cMsgTextMaxH) then textH := Result.Px(cMsgTextMaxH);
  if textH < 1 then textH := 1;
  lbl.SetBounds(Result.Px(cMsgIconCol), Result.TitleHeight + Result.Px(12), textW, textH);
  def := ordered[0];
  defAt := 0;
  { #441: a default the caller names, when the dialog has that button. }
  if AHasDefault then
    for i := 0 to High(ordered) do
      if ordered[i] = ADefaultButton then
      begin
        def := ADefaultButton;
        defAt := i;
      end;
  // Esc / title-bar X both dismiss the message dialog to mrCancel (FCancelResult stays
  // the CreateNew default); ACancel is left for custom TTyDialog subclasses to use.
  for i := 0 to High(ordered) do
    Result.AddButton(TyMsgButtonCaption(ordered[i]), TyMsgButtonResult(ordered[i]),
      ordered[i] = def, False);
  { The dialog opens on it. (Without a named default the form focuses its first tab stop by
    itself, which is the first button: the same one.) }
  if AHasDefault then
    Result.ActiveControl := Result.Buttons[defAt];
  // store the message-icon symbol + semantic colour so Paint can draw it
  Result.SetMessageIcon(TyMsgTypeSymbol(ADlgType), ADlgType);
  // Size the dialog to the text, not the other way round. The content is at least the icon
  // column tall; AutoSizeToContent already widens for the button bar when that is wider.
  contentH := textH;
  if contentH < Result.Px(cMsgIconH) then contentH := Result.Px(cMsgIconH);
  Result.AutoSizeToContent(Result.Px(cMsgIconCol) + textW + Result.Px(4), contentH);
end;

function TyBuildMessageDialog(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; const ATitle: string): TTyDialog;
begin
  Result := BuildMessageDialog(AMsg, ADlgType, AButtons, False, mbOK, ATitle);
end;

function TyBuildMessageDialog(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons;
  ADefaultButton: TMsgDlgBtn; const ATitle: string): TTyDialog;
begin
  Result := BuildMessageDialog(AMsg, ADlgType, AButtons, True, ADefaultButton, ATitle);
end;

// Show a built dialog modally and free it (leak-safe). Shared by the globals + the component.
function RunDialogModal(ADlg: TTyDialog): TModalResult;
begin
  try Result := ADlg.ShowModal; finally ADlg.Free; end;
end;

function TyMessageDlg(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint): TModalResult;
var d: TTyDialog;
begin
  d := TyBuildMessageDialog(AMsg, ADlgType, AButtons);
  d.HelpContext := AHelpCtx;   // reserved for a future help-context wiring (LCL-API parity)
  Result := RunDialogModal(d);
end;

function TyMessageDlg(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint;
  ADefaultButton: TMsgDlgBtn): TModalResult;
var d: TTyDialog;
begin
  d := TyBuildMessageDialog(AMsg, ADlgType, AButtons, ADefaultButton);
  d.HelpContext := AHelpCtx;
  Result := RunDialogModal(d);
end;

function TyMessageDlgPos(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint; X, Y: Integer): TModalResult;
var d: TTyDialog;
begin
  d := TyBuildMessageDialog(AMsg, ADlgType, AButtons);
  d.HelpContext := AHelpCtx;   // reserved for a future help-context wiring (LCL-API parity)
  d.Position := poDesigned; d.Left := X; d.Top := Y;
  Result := RunDialogModal(d);
end;

function TyMessageDlgPos(const AMsg: string; ADlgType: TMsgDlgType; AButtons: TMsgDlgButtons; AHelpCtx: Longint; X, Y: Integer;
  ADefaultButton: TMsgDlgBtn): TModalResult;
var d: TTyDialog;
begin
  d := TyBuildMessageDialog(AMsg, ADlgType, AButtons, ADefaultButton);
  d.HelpContext := AHelpCtx;
  d.Position := poDesigned; d.Left := X; d.Top := Y;
  Result := RunDialogModal(d);
end;

procedure TyShowMessage(const AMsg: string);
begin TyMessageDlg(AMsg, mtInformation, [mbOK]); end;

{ TTyCustomMessage }

constructor TTyCustomMessage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDlgType := mtInformation;
  FButtons := [mbOK];
  FDefaultButton := mbOK;
end;

function TTyCustomMessage.GetDefaultButton: TMsgDlgBtn;
begin
  if FDefaultButtonSet then
    Result := FDefaultButton
  else
    Result := TyMsgOrderedButtons(FButtons)[0];   { what the dialog picks by itself }
end;

procedure TTyCustomMessage.SetDefaultButton(AValue: TMsgDlgBtn);
begin
  FDefaultButton := AValue;
  FDefaultButtonSet := True;
end;

function TTyCustomMessage.IsDefaultButtonStored: Boolean;
begin
  Result := FDefaultButtonSet;
end;

function TTyCustomMessage.BuildForm: TTyDialog;
begin
  if FDefaultButtonSet then
    Result := TyBuildMessageDialog(FMsg, FDlgType, FButtons, FDefaultButton, FTitle)
  else
    Result := TyBuildMessageDialog(FMsg, FDlgType, FButtons, FTitle);
  TyForwardDialogEvents(Self, Result, FOnShow, FOnClose, FOnCanClose);   // relay LCL-parity events
end;

function TTyCustomMessage.Execute: TModalResult;
begin
  Result := RunDialogModal(BuildForm);
end;

{ Input dialog }

// Places a wrapped prompt label at the top of the content area (parented to ADlg).
// Returns the y (in dialog client coords) just below the prompt. AWidth is device px.
function TyPlacePrompt(ADlg: TTyDialog; const APrompt: string; AWidth: Integer): Integer;
var lbl: TTyLabel; r: TRect;
begin
  r := ADlg.ContentRect;
  lbl := TTyLabel.Create(ADlg);
  lbl.Parent := ADlg;
  lbl.WordWrap := True;
  lbl.Caption := APrompt;
  { 20 is a floor, 6 the gap -- the row the NEXT control starts on is read back off the label,
    because a theme that gives TyLabel padding (or simply a bigger font) makes it taller than
    the 20 asked for while a literal 26 stride would not move, putting the input on top of it. }
  Result := TyStackRow(lbl, r.Left + ADlg.Px(TyDlgPad), r.Top + ADlg.Px(TyDlgPad), AWidth,
    ADlg.Px(20), ADlg.Px(6));
end;

function TyBuildInputDialog(const ACaption, APrompt, ADefault: string; out AEdit: TTyEdit): TTyDialog;
var y, pad, editW, editH: Integer;
begin
  Result := TTyDialog.CreateNew(Application);
  Result.Caption := ACaption;
  pad := Result.Px(TyDlgPad);
  editW := Result.Px(TyDlgEditW);
  editH := Result.Px(TyDlgEditH);
  y := TyPlacePrompt(Result, APrompt, editW);
  AEdit := TTyEdit.Create(Result);
  AEdit.Parent := Result;
  AEdit.Text := ADefault;
  AEdit.SetBounds(Result.ContentRect.Left + pad, y, editW, editH);
  Result.AddButton(rsMsgBtnOK, mrOK, True, False);
  Result.AddButton(rsMsgBtnCancel, mrCancel, False, True);
  Result.AutoSizeToContent(editW + pad, y + editH + pad - Result.ContentRect.Top);
end;

function TyInputResult(AEdit: TTyEdit; const ADefault: string; AResult: TModalResult): string;
begin
  if AResult = mrOK then Result := AEdit.Text else Result := ADefault;
end;

function TyInputBox(const ACaption, APrompt, ADefault: string): string;
var d: TTyDialog; e: TTyEdit;
begin
  d := TyBuildInputDialog(ACaption, APrompt, ADefault, e);
  try Result := TyInputResult(e, ADefault, d.ShowModal); finally d.Free; end;
end;

function TyInputQuery(const ACaption, APrompt: string; var AValue: string): Boolean;
var d: TTyDialog; e: TTyEdit; mr: TModalResult;
begin
  d := TyBuildInputDialog(ACaption, APrompt, AValue, e);
  try
    mr := d.ShowModal;
    Result := (mr = mrOK);
    if Result then AValue := e.Text;
  finally d.Free; end;
end;

{ TTyCustomInputDialog }

function TTyCustomInputDialog.Execute: Boolean;
var d: TTyDialog; e: TTyEdit;
begin
  // Inline the build/show (rather than call TyInputQuery) so the wrapper's own
  // OnShow/OnClose/OnCanClose can be forwarded onto the form before ShowModal.
  d := TyBuildInputDialog(FCaption, FPrompt, FValue, e);
  try
    TyForwardDialogEvents(Self, d, FOnShow, FOnClose, FOnCanClose);
    Result := (d.ShowModal = mrOK);
    if Result then FValue := e.Text;
  finally d.Free; end;
end;

{ Password dialog }

function TyBuildPasswordDialog(const ACaption, APrompt, APasswordChar: string; out AEdit: TTyEdit): TTyDialog;
var y, pad, editW, editH: Integer;
begin
  Result := TTyDialog.CreateNew(Application);
  Result.Caption := ACaption;
  pad := Result.Px(TyDlgPad);
  editW := Result.Px(TyDlgEditW);
  editH := Result.Px(TyDlgEditH);
  y := TyPlacePrompt(Result, APrompt, editW);
  AEdit := TTyEdit.Create(Result);
  AEdit.Parent := Result;
  AEdit.PasswordChar := APasswordChar;
  AEdit.SetBounds(Result.ContentRect.Left + pad, y, editW, editH);
  Result.AddButton(rsMsgBtnOK, mrOK, True, False);
  Result.AddButton(rsMsgBtnCancel, mrCancel, False, True);
  Result.AutoSizeToContent(editW + pad, y + editH + pad - Result.ContentRect.Top);
end;

function TyPasswordBox(const ACaption, APrompt: string): string;
var d: TTyDialog; e: TTyEdit;
begin
  d := TyBuildPasswordDialog(ACaption, APrompt, TyDefaultPasswordChar, e);
  try
    if d.ShowModal = mrOK then Result := e.Text else Result := '';
  finally d.Free; end;
end;

function TyPasswordQuery(const ACaption, APrompt: string; var AValue: string): Boolean;
var d: TTyDialog; e: TTyEdit;
begin
  d := TyBuildPasswordDialog(ACaption, APrompt, TyDefaultPasswordChar, e);
  try
    Result := (d.ShowModal = mrOK);
    if Result then AValue := e.Text;
  finally d.Free; end;
end;

{ TTyCustomPasswordDialog }

constructor TTyCustomPasswordDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPasswordChar := TyDefaultPasswordChar;
end;

function TTyCustomPasswordDialog.Execute: Boolean;
var d: TTyDialog; e: TTyEdit;
begin
  d := TyBuildPasswordDialog(FCaption, FPrompt, FPasswordChar, e);
  try
    TyForwardDialogEvents(Self, d, FOnShow, FOnClose, FOnCanClose);
    Result := (d.ShowModal = mrOK);
    if Result then FValue := e.Text;
  finally d.Free; end;
end;

{ TTyTextDialogForm }

procedure TTyTextDialogForm.LayoutContent;
var r: TRect;
begin
  if FMemo = nil then Exit;
  r := ContentRect;
  FMemo.SetBounds(r.Left + Px(TyDlgPad), FPromptBottom,
    (r.Right - r.Left) - 2 * Px(TyDlgPad), r.Bottom - FPromptBottom - Px(TyDlgPad));
end;

{ Text dialog free functions }

function TyBuildTextDialog(const ACaption, APrompt, ADefault: string; out AMemo: TTyMemo): TTyTextDialogForm;
var y: Integer;
begin
  Result := TTyTextDialogForm.CreateNew(Application);
  Result.Resizable := True;
  Result.Caption := ACaption;
  Result.Constraints.MinWidth := Result.Px(320);
  Result.Constraints.MinHeight := Result.Px(220);
  y := TyPlacePrompt(Result, APrompt, Result.Px(380));
  Result.FPromptBottom := y;
  AMemo := TTyMemo.Create(Result);
  AMemo.Parent := Result;
  AMemo.Text := ADefault;
  Result.FMemo := AMemo;
  Result.AddButton(rsMsgBtnOK, mrOK, True, False);
  Result.AddButton(rsMsgBtnCancel, mrCancel, False, True);
  Result.AutoSizeToContent(Result.Px(420), Result.Px(260) - Result.ContentRect.Top);  // roomy default
  Result.LayoutContent;   // place the memo into the content area
end;

function TyTextQuery(const ACaption, APrompt: string; var AValue: string): Boolean;
var d: TTyTextDialogForm; m: TTyMemo;
begin
  d := TyBuildTextDialog(ACaption, APrompt, AValue, m);
  try
    Result := (d.ShowModal = mrOK);
    if Result then AValue := m.Text;
  finally d.Free; end;
end;

{ TTyCustomTextDialog }

function TTyCustomTextDialog.Execute: Boolean;
var d: TTyTextDialogForm; m: TTyMemo;
begin
  // Inline (rather than call TyTextQuery) so the wrapper's events forward before ShowModal.
  d := TyBuildTextDialog(FCaption, FPrompt, FValue, m);
  try
    TyForwardDialogEvents(Self, d, FOnShow, FOnClose, FOnCanClose);
    Result := (d.ShowModal = mrOK);
    if Result then FValue := m.Text;
  finally d.Free; end;
end;

{ TTySelectValueForm }

// Double-clicking a row with a valid selection confirms the dialog.
// Must be a method (TNotifyEvent = "of object") — plain procedures cannot be assigned.
procedure TTySelectValueForm.ListDblClick(Sender: TObject);
begin
  if TTyListBox(Sender).ItemIndex >= 0 then ModalResult := mrOK;
end;

function TTySelectValueForm.CloseQuery: Boolean;
begin
  if (ModalResult = mrOK) and (FList <> nil) and (FList.ItemIndex < 0) then Exit(False);
  Result := inherited CloseQuery;
end;

{ Select-value dialog }

function TyBuildSelectValueDialog(const ACaption, APrompt: string; AItems: TStrings;
  AInitialIndex: Integer; out AList: TTyListBox): TTyDialog;
var f: TTySelectValueForm; y, listH, pad, editW: Integer;
begin
  f := TTySelectValueForm.CreateNew(Application);
  Result := f;
  Result.Caption := ACaption;
  pad := Result.Px(TyDlgPad);
  editW := Result.Px(TyDlgEditW);
  y := TyPlacePrompt(Result, APrompt, editW);
  AList := TTyListBox.Create(Result);
  AList.Parent := Result;
  f.FList := AList;
  if AItems <> nil then AList.Items.Assign(AItems);
  if (AInitialIndex >= 0) and (AInitialIndex < AList.Items.Count) then
    AList.ItemIndex := AInitialIndex;
  listH := Result.Px(160);
  AList.SetBounds(Result.ContentRect.Left + pad, y, editW, listH);
  AList.OnDblClick := @f.ListDblClick;   // double-click a row confirms
  Result.AddButton(rsMsgBtnOK, mrOK, True, False);
  Result.AddButton(rsMsgBtnCancel, mrCancel, False, True);
  Result.AutoSizeToContent(editW + pad, y + listH + pad - Result.ContentRect.Top);
end;

function TySelectValueResult(AList: TTyListBox; AInitialIndex: Integer;
  AResult: TModalResult): Integer;
begin
  if AResult = mrOK then Result := AList.ItemIndex else Result := AInitialIndex;
end;

function TySelectValue(const ACaption, APrompt: string; AItems: TStrings;
  var AIndex: Integer): Boolean;
var d: TTyDialog; lb: TTyListBox;
begin
  d := TyBuildSelectValueDialog(ACaption, APrompt, AItems, AIndex, lb);
  try
    Result := (d.ShowModal = mrOK);
    if Result then AIndex := lb.ItemIndex;
  finally d.Free; end;
end;

{ TTyCustomSelectValueDialog }

constructor TTyCustomSelectValueDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TStringList.Create;
  FItemIndex := -1;
end;

destructor TTyCustomSelectValueDialog.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TTyCustomSelectValueDialog.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);
end;

function TTyCustomSelectValueDialog.SelectedText: string;
begin
  if (FItemIndex >= 0) and (FItemIndex < FItems.Count) then
    Result := FItems[FItemIndex]
  else
    Result := '';
end;

function TTyCustomSelectValueDialog.Execute: Boolean;
var d: TTyDialog; lb: TTyListBox;
begin
  // Inline (rather than call TySelectValue) so the wrapper's events forward before ShowModal.
  d := TyBuildSelectValueDialog(FCaption, FPrompt, FItems, FItemIndex, lb);
  try
    TyForwardDialogEvents(Self, d, FOnShow, FOnClose, FOnCanClose);
    Result := (d.ShowModal = mrOK);
    if Result then FItemIndex := lb.ItemIndex;
  finally d.Free; end;
end;

end.
