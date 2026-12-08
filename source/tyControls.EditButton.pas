unit tyControls.EditButton;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, Forms, LCLType, LCLIntf, LMessages, ImgList,
  BGRABitmap,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.Edit, tyControls.ImageDraw, tyControls.Menu;

const
  { The largest an icon on an edit button is drawn, logical px: an LCL TEditButton glyph's size.
    The image, the file and the folder icons; the auto width measures the button by it. }
  TyEditButtonIconSize = 16;

type
  TTyCustomEditButton = class;

  { What the file and folder edits ask before they write a chosen name: Value may be changed,
    or set to '' to refuse it. LCL's TAcceptFileNameEvent, declared here rather than taken from
    LCL's EditBtn, which would bring LCL's calendar, calculator and time pop-ups into every
    program that uses them. A handler written for LCL's assigns as it is. }
  TTyAcceptFileNameEvent = procedure(Sender: TObject; var Value: String) of object;

  { The pictures TyDrawEditButtonIcon draws: a file (TTyFileNameEdit), a folder
    (TTyDirectoryEdit), a magnifier and a microphone (TTySearchBox's SearchIndicator) and a
    cross (TTySearchBox's clear button). }
  TTyEditButtonIcon = (ebiFile, ebiFolder, ebiSearch, ebiMicrophone, ebiClear);

  { #434. Which of an edit button's two buttons: the main one (Button, ButtonCaption, ...), the
    second one (SecondButton), or neither -- the text. }
  TTyEditButtonPart = (ebpNone, ebpMain, ebpSecond);

  { #434. Where the second button sits: on the side opposite the main button (VCL
    TButtonedEdit's LeftButton / RightButton), or beside the main button, between it and the
    text (a clear button next to a "..." button). }
  TTyEditSecondButtonPlacement = (sbpOpposite, sbpBeside);

  { #334. What LCL code reaches through TEditButton.Button (a TSpeedButton there): the button's
    Enabled, Visible, Caption, Hint, Width, Cursor, Flat, Images / ImageIndex / ImageName and
    Click. Not a control -- the button is painted inside the edit's frame -- but the same members,
    so `EditButton1.Button.Enabled := False` keeps working. Caption, Hint, Width, Cursor, Flat and
    the images are the edit's own ButtonCaption, ButtonHint, ButtonWidth, ButtonCursor, Flat,
    Images, ImageIndex and ImageName: one value, two ways in, as LCL forwards ButtonCaption to
    Button.Caption. Enabled and Visible exist only here, True by default and not saved with the
    form, as in LCL. }
  TTyEditButtonButton = class(TPersistent)
  private
    FEdit: TTyCustomEditButton;
    function GetEnabled: Boolean;
    procedure SetEnabled(AValue: Boolean);
    function GetVisible: Boolean;
    procedure SetVisible(AValue: Boolean);
    function GetCaption: TCaption;
    procedure SetCaption(const AValue: TCaption);
    function GetHint: TTranslateString;
    procedure SetHint(const AValue: TTranslateString);
    function GetWidth: Integer;
    procedure SetWidth(AValue: Integer);
    function GetCursor: TCursor;
    procedure SetCursor(AValue: TCursor);
    function GetFlat: Boolean;
    procedure SetFlat(AValue: Boolean);
    function GetImages: TCustomImageList;
    procedure SetImages(AValue: TCustomImageList);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    function GetImageName: string;
    procedure SetImageName(const AValue: string);
  protected
    function GetOwner: TPersistent; override;
  public
    constructor Create(AEdit: TTyCustomEditButton);
    { A click on the button, when it responds (TTyCustomEditButton.ClickButton). }
    procedure Click;
    property Enabled: Boolean read GetEnabled write SetEnabled;
    property Visible: Boolean read GetVisible write SetVisible;
    property Caption: TCaption read GetCaption write SetCaption;
    property Hint: TTranslateString read GetHint write SetHint;
    property Width: Integer read GetWidth write SetWidth;
    property Cursor: TCursor read GetCursor write SetCursor;
    property Flat: Boolean read GetFlat write SetFlat;
    property Images: TCustomImageList read GetImages write SetImages;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex;
    property ImageName: string read GetImageName write SetImageName;
  end;

  { #434. The edit's second button -- VCL TButtonedEdit has a button at each side, LCL's
    TEditButton one. Hidden until Visible is set. It is drawn and pressed like the main button,
    in the same frame, with the same Flat and Spacing; its icon comes from the edit's Images (one
    list for both buttons, as in VCL), by ImageName or ImageIndex. Placement puts it on the far
    side of the field (the default) or beside the main button. A click fires the edit's
    OnSecondButtonClick; with a DropDownMenu the button works on the press and the menu opens
    under it, after the event. Saved with the form as SecondButton.Visible, ... }
  TTyEditSecondButton = class(TPersistent)
  private
    FEdit: TTyCustomEditButton;
    FImageRef: TTyImageRef;
    FCaption: TCaption;
    FCursor: TCursor;
    FDropDownMenu: TTyPopupMenu;
    FEnabled: Boolean;
    FHint: TTranslateString;
    FPlacement: TTyEditSecondButtonPlacement;
    FVisible: Boolean;
    FWidth: Integer;
    procedure SetCaption(const AValue: TCaption);
    procedure SetDropDownMenu(AValue: TTyPopupMenu);
    procedure SetEnabled(AValue: Boolean);
    procedure SetPlacement(AValue: TTyEditSecondButtonPlacement);
    procedure SetVisible(AValue: Boolean);
    procedure SetWidth(AValue: Integer);
    function GetImageName: string;
    procedure SetImageName(const AValue: string);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    function ImageIndexIsStored: Boolean;
  protected
    function GetOwner: TPersistent; override;
  public
    constructor Create(AEdit: TTyCustomEditButton);
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    { A click on the second button, when it responds (TTyCustomEditButton.ClickSecondButton). }
    procedure Click;
  published
    property Caption: TCaption read FCaption write SetCaption;
    { crDefault is the arrow, as over the main button. }
    property Cursor: TCursor read FCursor write FCursor default crDefault;
    property DropDownMenu: TTyPopupMenu read FDropDownMenu write SetDropDownMenu;
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    property Hint: TTranslateString read FHint write FHint;
    { ImageName before ImageIndex: a name read from the form wins over an index (TTyImageRef). }
    property ImageName: string read GetImageName write SetImageName;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    property Placement: TTyEditSecondButtonPlacement read FPlacement write SetPlacement
      default sbpOpposite;
    property Visible: Boolean read FVisible write SetVisible default False;
    { 0 = the theme's --field-button-width, or what the icon or caption needs; otherwise
      logical px. }
    property Width: Integer read FWidth write SetWidth default 0;
  end;

  { #334. An edit with a button inside its frame -- the counterpart of LCL's TEditButton
    (editbtn.pas), the usual "..." picker. The properties carry LCL's names and meaning, so a
    migrated form mostly changes its class name; what differs is in docs/controls/editbutton.md.

    The button is part of the field: painted in the edit's reserved zone (the trailing hook, or
    the leading one when Layout puts it on the left), clipped inside the frame, with no window
    handle of its own. Button (TTyEditButtonButton) stands in for LCL's TSpeedButton for the
    members code uses on it. It looks like the spin edit's buttons (TyFillFieldButton):
    TyButton's background, :hover under the pointer and :active while pressed; Flat leaves the
    resting state unfilled, as the spin buttons are.

    A click is the button's: mouse DOWN on the button and UP still on it, as on a button (press,
    drag off, release does nothing). It places no caret and fires none of the edit's OnClick,
    OnDblClick, OnMouseDown or OnMouseUp, as LCL's separate button. It does not move the focus
    into the edit unless FocusOnButtonClick -- on Win32 and Qt; LCL-GTK2 focuses a control
    before the press reaches it, here as for LCL's own TEditButton. A press that lost its mouse
    capture (a modal dialog run from the click) is let go of. ReadOnly, Button.Enabled = False and a disabled control turn the button
    off: nothing lights, nothing fires, and it is drawn in the disabled look. Button.Visible =
    False takes it away and gives the text its room. DirectInput = False makes the text the
    button's and the program's only: typing, paste and the input method do nothing there.

    #434: a second button (SecondButton, OnSecondButtonClick) -- VCL TButtonedEdit's other
    button -- follows every rule above but ButtonOnlyWhenFocused and FocusOnButtonClick's
    absence: it is the main button's twin at the far side of the field, or beside it. Either
    button may carry a DropDownMenu (DropDownMenu, SecondButton.DropDownMenu): the button then
    works on the press and the menu opens under it once the click event has run.

    Extensible the usual way: ButtonClick (fires OnButtonClick) and PaintButtonContent (an
    image, else the caption, else an ellipsis) are virtual, and so are the button's theme width
    and whether it fires on the press -- TTyCustomComboEdit is this control with a drop
    chevron that fires on the press. The second button has SecondButtonClick,
    PaintSecondButtonContent, SecondButtonContentWidth and SecondButtonShown. Theme: 'TyEdit' for
    the field, 'TyButton' for the buttons' fill and ink; no keys of its own. }
  TTyCustomEditButton = class(TTyCustomEdit)
  private
    FButton: TTyEditButtonButton;
    FImageRef: TTyImageRef;
    FSecond: TTyEditSecondButton;
    FButtonCaption: TCaption;
    FButtonWidth: Integer;
    FButtonHint: TTranslateString;
    FButtonCursor: TCursor;
    FButtonOnlyWhenFocused: Boolean;
    FButtonEnabled: Boolean;
    FButtonVisible: Boolean;
    FDirectInput: Boolean;
    FDropDownMenu: TTyPopupMenu;
    FFocusOnButtonClick: Boolean;
    FFlat: Boolean;
    FLayout: TLeftRight;
    FSpacing: Integer;
    FOnButtonClick: TNotifyEvent;
    FOnSecondButtonClick: TNotifyEvent;
    { The focus came in with the left button held and brought the main button with it (GTK2
      focuses before the press arrives): that press is the text's. Cleared by the next press. }
    FBtnFocusPress: Boolean;
    FHintPart: TTyEditButtonPart;   // what the pointer was over at the last move (the hint's side)
    FCursorPart: TTyEditButtonPart; // ...and the cursor's (ZoneCursor has no point to ask about)
    FHotPart: TTyEditButtonPart;    // the usable button under the pointer
    FPressPart: TTyEditButtonPart;  // the left button went down on this button (usable or not), not yet up
    FBtnHeld: Boolean;      // ...and the button took it: it is held
    FBtnHeldInside: Boolean;  // ...and the pointer is still over it (the pressed look, the click)
    FDroppingList: Boolean;   // Notification is taking a list from both image references
    procedure SetButtonCaption(const AValue: TCaption);
    procedure SetButtonWidth(AValue: Integer);
    procedure SetButtonCursor(AValue: TCursor);
    procedure SetButtonOnlyWhenFocused(AValue: Boolean);
    procedure SetButtonEnabled(AValue: Boolean);
    procedure SetButtonVisible(AValue: Boolean);
    procedure SetDropDownMenu(AValue: TTyPopupMenu);
    procedure SetFlat(AValue: Boolean);
    procedure SetLayout(AValue: TLeftRight);
    procedure SetSpacing(AValue: Integer);
    procedure SetSecondButton(AValue: TTyEditSecondButton);
    function GetImages: TCustomImageList;
    procedure SetImages(AValue: TCustomImageList);
    function GetImageName: string;
    procedure SetImageName(const AValue: string);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    function ImageIndexIsStored: Boolean;
    procedure ImageRefChanged(Sender: TObject);
    procedure SetHotPart(AValue: TTyEditButtonPart);
    { The theme's --field-button-width, logical px: the main button's width unless a descendant
      says otherwise (ThemeButtonWidth), and always the second button's. }
    function FieldButtonWidth: Integer;
    { Per button: shown (takes room), usable (responds), width (device px), side, rect (client
      px, the field's full height), state, hint, cursor, menu, fires on the press. }
    function PartShown(APart: TTyEditButtonPart): Boolean;
    function PartUsable(APart: TTyEditButtonPart): Boolean;
    function PartWidthPx(APart: TTyEditButtonPart; APPI: Integer): Integer;
    function PartOnRight(APart: TTyEditButtonPart): Boolean;
    function PartRect(APart: TTyEditButtonPart; APPI: Integer): TRect;
    function PartStates(APart: TTyEditButtonPart): TTyStateSet;
    function PartHint(APart: TTyEditButtonPart): TTranslateString;
    { The hint shown over APart: its own, or the control's when it has none. }
    function PartHintText(APart: TTyEditButtonPart): string;
    function PartMenu(APart: TTyEditButtonPart): TTyPopupMenu;
    function PartClicksOnPress(APart: TTyEditButtonPart): Boolean;
    { The button under client point (X, Y), or ebpNone. }
    function PartAt(X, Y: Integer): TTyEditButtonPart;
    { The buttons' room on one side: their widths plus Spacing, or 0 with none shown there. }
    function SideReserve(ARight: Boolean; APPI: Integer): Integer;
    { The click: the button's event, then its menu, then the focus (FocusOnButtonClick). }
    procedure ClickPart(APart: TTyEditButtonPart);
    { The buttons on one side, from the field's edge in: AZone is the reserved zone the edit
      hands the painter. }
    procedure PaintSide(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet;
      ARight: Boolean);
    { One button: its column of width AWidth whose outer edge is AOuter (the field's edge when
      AAtEdge, else the neighbour's inner edge), and the field inside its frame there. }
    procedure PaintPart(APart: TTyEditButtonPart; APainter: TTyPainter; const AZone: TRect;
      const AStyle: TTyStyleSet; AOuter, AWidth: Integer; AAtEdge, ARight: Boolean);
    { An image of AImageRef, else ACaption, else an ellipsis, in AInk inside ARect. }
    procedure PaintStockContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor; AImageRef: TTyImageRef;
      const ACaption: TCaption; ADisabled: Boolean);
    function StockContentWidth(AImageRef: TTyImageRef; const ACaption: TCaption;
      APPI: Integer): Integer;
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    { ShowModal sends it to the control holding the capture: the press is over. }
    procedure WMCancelMode(var Message: TLMessage); message LM_CANCELMODE;
    { Drops a press in progress: not held, not drawn pressed, its release not the button's. }
    procedure CancelButtonPress;
  protected
    { Each side's buttons' room: their widths plus Spacing, while one is shown there; 0
      otherwise. The main button's side is Layout's; the second's is the other one, or the
      main's with Placement = sbpBeside. }
    function RightReserve(APPI: Integer): Integer; override;
    function LeftReserve(APPI: Integer): Integer; override;
    procedure PaintTrailing(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); override;
    procedure PaintLeading(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); override;
    { The cursor gives way over the buttons themselves, not over the Spacing beside them. }
    function PointInWidget(X, Y: Integer): Boolean; override;
    { The cursor of the button under the pointer (ButtonCursor, SecondButton.Cursor); crDefault
      (LCL's default) is the arrow, as over the spin buttons. }
    function ZoneCursor: TCursor; override;
    { ReadOnly, or DirectInput = False. }
    function UserInputLocked: Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    { Not for a press that began on a button: the edit's OnClick / OnDblClick are the text's. }
    procedure Click; override;
    procedure DblClick; override;
    { Whether the left mouse button is down now (GetKeyState). Virtual for a test. }
    function LeftButtonIsDown: Boolean; virtual;
    { The pointer crossed between the text and a button while they have different hints:
      the hint showing is cancelled so the other one comes (LCL 3.0 does not ask again while
      the pointer stays on one control). Virtual for a test. }
    procedure HintZoneChanged; virtual;
    procedure Loaded; override;
    { A form converted from LCL's TEditButton, TFileNameEdit or TDirectoryEdit loads: what LCL
      streams there that this control has no use for -- NumGlyphs, which has no default and so
      is in every such form, a Glyph (Glyph.Data) and ImageWidth -- is read past and dropped
      (TTyRetiredPaths). The rest of LCL's (Color, ParentColor, ParentFont, BorderStyle,
      BiDiMode, ParentBiDiMode) are written only when set; the docs list them. }
    procedure ReadState(Reader: TReader); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The button's width when ButtonWidth is 0, LOGICAL px: the theme's --field-button-width,
      read live so it follows density. TTyCustomComboEdit answers the drop zone's width. }
    function ThemeButtonWidth: Integer; virtual;
    { False: the button fires on the release, as a button does. True: on the press, as a drop-
      down opens (TTyCustomComboEdit). A button with a DropDownMenu fires on the press either
      way. }
    function ButtonClicksOnPress: Boolean; virtual;
    { Draw what is on the button inside ARect (the button's column, between the field's vertical
      paddings) in AInk, the ink of the state it is drawn in: an image of Images when ImageName /
      ImageIndex resolve to one, else ButtonCaption, else an ellipsis drawn with the painter. }
    procedure PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor); virtual;
    { The click: fires OnButtonClick. Runs for a click on a usable button and for ClickButton. }
    procedure ButtonClick; virtual;
    { The button has content of its own to show: an image ImageName / ImageIndex resolves to,
      or a ButtonCaption. A descendant with a default picture draws it only when this is False. }
    function HasOwnButtonContent: Boolean;
    { The button takes up room now: Button.Visible, and the field focused when
      ButtonOnlyWhenFocused (always in the designer, as LCL's CalcButtonVisible). }
    function ButtonShown: Boolean;
    { The button responds: the control enabled, Button.Enabled, Button.Visible, not ReadOnly. }
    function ButtonUsable: Boolean;
    { The button's width in device px at APPI: ButtonWidth when set; else the theme's width, or
      the content (ButtonContentWidth) with the field's horizontal padding on both sides when
      that is wider. }
    function ButtonWidthPx(APPI: Integer): Integer;
    { The width, device px at APPI, of what the button shows of its own -- an image (its icon
      size), a caption (its text) -- or 0 for a mark sized to the theme's width (the ellipsis,
      a chevron). A descendant with a default picture answers its size. }
    function ButtonContentWidth(APPI: Integer): Integer; virtual;
    { The state the button is drawn in: [tysDisabled] when it does not respond, else pressed
      (held, pointer on it), hovered or normal. }
    function ButtonStates: TTyStateSet;

    { #434. The second button's twins of the above. SecondButtonShown is SecondButton.Visible;
      a descendant that shows it on a condition of its own (TTySearchBox's clear button, only
      while there is text) answers that, and calls ReservesChanged when the answer changes. }
    function SecondButtonShown: Boolean; virtual;
    function SecondButtonUsable: Boolean;
    function SecondButtonWidthPx(APPI: Integer): Integer;
    function SecondButtonContentWidth(APPI: Integer): Integer; virtual;
    function SecondButtonStates: TTyStateSet;
    function HasOwnSecondButtonContent: Boolean;
    procedure PaintSecondButtonContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor); virtual;
    { The second button's click: fires OnSecondButtonClick. }
    procedure SecondButtonClick; virtual;
    { The second button is shown on the right side (ARight) or the left one. }
    function SideHasSecondButton(ARight: Boolean): Boolean;
    { Open AMenu under the button at AButtonRect (client px), as a drop-down opens: its left
      edge, or its right edge in a right-to-left control. Only with a window: a control without
      one (a headless test) has nowhere to open it. Virtual for a test. }
    procedure PopupButtonMenu(AMenu: TTyPopupMenu; const AButtonRect: TRect); virtual;

    property ButtonCaption: TCaption read FButtonCaption write SetButtonCaption;
    { 0 = the theme's width (ThemeButtonWidth), following density; otherwise logical px. }
    property ButtonWidth: Integer read FButtonWidth write SetButtonWidth default 0;
    property ButtonHint: TTranslateString read FButtonHint write FButtonHint;
    property ButtonCursor: TCursor read FButtonCursor write SetButtonCursor default crDefault;
    property ButtonOnlyWhenFocused: Boolean read FButtonOnlyWhenFocused
      write SetButtonOnlyWhenFocused default False;
    property DirectInput: Boolean read FDirectInput write FDirectInput default True;
    { #434. A menu the main button opens under itself (VCL TEditButton.DropDownMenu). }
    property DropDownMenu: TTyPopupMenu read FDropDownMenu write SetDropDownMenu;
    property FocusOnButtonClick: Boolean read FFocusOnButtonClick write FFocusOnButtonClick default False;
    property Flat: Boolean read FFlat write SetFlat default False;
    { LCL's meaning: where the TEXT is. taLeftJustify (the default) = text left, button right;
      taRightJustify = text right, button left. }
    property Layout: TLeftRight read FLayout write SetLayout default taLeftJustify;
    { Logical px between the text area and the buttons. }
    property Spacing: Integer read FSpacing write SetSpacing default 0;
    property Images: TCustomImageList read GetImages write SetImages;
    property ImageName: string read GetImageName write SetImageName;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    { #434. The second button. }
    property SecondButton: TTyEditSecondButton read FSecond write SetSecondButton;
    property OnButtonClick: TNotifyEvent read FOnButtonClick write FOnButtonClick;
    property OnSecondButtonClick: TNotifyEvent read FOnSecondButtonClick write FOnSecondButtonClick;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { What a click on the button does -- ButtonClick, then the button's DropDownMenu, then the
      focus when FocusOnButtonClick -- when the button is usable (ButtonUsable). There is no key
      for it, as in LCL. }
    procedure ClickButton;
    { #434. The same for the second button, when it is usable (SecondButtonUsable). }
    procedure ClickSecondButton;
    { The button in client px at APPI, the field's full height; empty while it is not shown. }
    function ButtonRect(APPI: Integer): TRect;
    { #434. The second button's, likewise. }
    function SecondButtonRect(APPI: Integer): TRect;
    { LCL's TEditButton.Button: the members code uses on the button (TTyEditButtonButton).
      Public, not published, as on LCL's TEditButton; declared here rather than re-declared on
      each final class, which holds published properties only. }
    property Button: TTyEditButtonButton read FButton;
  end;

  { TTyEditButton publishes TTyCustomEditButton's properties; everything lives in TTyCustomEditButton. }
  TTyEditButton = class(TTyCustomEditButton)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property AutoSize;
    property BorderWidth;
    property DragMode;
    property DragKind;
    property DragCursor;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnShowHint;
    property PopupMenu;
    property Constraints;
    property BorderSpacing;
    property ParentShowHint;
    property Action;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property OnEditingDone;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Text;
    property ReadOnly;
    property MaxLength;
    property PasswordChar;
    property EchoMode;
    property HideSelection;
    property AutoSelect;
    property TextHint;
    property Alignment;
    property CharCase;
    property NumbersOnly;
    property Align;
    property Anchors;
    property OnChange;
    property ButtonCaption;
    property ButtonCursor;
    property ButtonHint;
    property ButtonOnlyWhenFocused;
    property ButtonWidth;
    property DirectInput;
    property DropDownMenu;
    property Flat;
    property FocusOnButtonClick;
    property Images;
    property ImageName;
    property ImageIndex;
    property Layout;
    property SecondButton;
    property Spacing;
    property OnButtonClick;
    property OnSecondButtonClick;
  end;

{ Draw AIcon in AInk, centred in ARect at the button's size (at most 16 logical px): the
  outline of Lucide's "file" / "folder" / "search" / "mic" / "x" -- the icon set the library
  bundles -- stroked as paths by the painter, so it needs no font, scales cleanly and takes the
  button's ink in every theme and state. }
procedure TyDrawEditButtonIcon(APainter: TTyPainter; const ARect: TRect;
  AIcon: TTyEditButtonIcon; AInk: TTyColor);

implementation

procedure TyDrawEditButtonIcon(APainter: TTyPainter; const ARect: TRect;
  AIcon: TTyEditButtonIcon; AInk: TTyColor);
const
  { Lucide (ISC), 24-unit grid, stroke 2, round caps and joins; the path's bounds in that grid. }
  cPath: array[TTyEditButtonIcon] of string = (
    'M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z M14 2v4a2 2 0 0 0 2 2h4',
    'M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4' +
      'a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z',
    'M19 11a8 8 0 1 1-16 0a8 8 0 1 1 16 0Z M21 21l-4.3-4.3',
    'M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z M19 10v2a7 7 0 0 1-14 0v-2 M12 19v3',
    'M18 6L6 18 M6 6l12 12');
  cBounds: array[TTyEditButtonIcon] of TRect = (
    (Left: 4; Top: 2; Right: 20; Bottom: 22),
    (Left: 2; Top: 3; Right: 22; Bottom: 20),
    (Left: 3; Top: 3; Right: 21; Bottom: 21),
    (Left: 5; Top: 2; Right: 19; Bottom: 22),
    (Left: 6; Top: 6; Right: 18; Bottom: 18));
var
  side, x0, y0: Integer;
  b: TRect;
  unitPx: Double;
begin
  side := ARect.Right - ARect.Left;
  if ARect.Bottom - ARect.Top < side then side := ARect.Bottom - ARect.Top;
  side := side - 2 * APainter.Scale(1);
  if side > APainter.Scale(TyEditButtonIconSize) then side := APainter.Scale(TyEditButtonIconSize);
  if side < 6 then Exit;
  x0 := ARect.Left + (ARect.Right - ARect.Left - side) div 2;
  y0 := ARect.Top + (ARect.Bottom - ARect.Top - side) div 2;
  unitPx := side / 24;
  b := cBounds[AIcon];
  APainter.SaveState;
  try
    APainter.SetLineCap(tlcRound);
    APainter.SetLineJoin(tljRound);
    APainter.BeginPath;
    APainter.SvgPathIn(cPath[AIcon], Rect(x0 + Round(b.Left * unitPx), y0 + Round(b.Top * unitPx),
      x0 + Round(b.Right * unitPx), y0 + Round(b.Bottom * unitPx)), True);
    { 2 grid units, handed over in LOGICAL px (StrokePath scales by the PPI itself). }
    APainter.StrokePath(AInk, 2 * unitPx * 96 / APainter.PPI);
  finally
    APainter.RestoreState;
  end;
end;

{ TTyEditButtonButton }

constructor TTyEditButtonButton.Create(AEdit: TTyCustomEditButton);
begin
  inherited Create;
  FEdit := AEdit;
end;

function TTyEditButtonButton.GetOwner: TPersistent;
begin
  Result := FEdit;
end;

procedure TTyEditButtonButton.Click;
begin
  FEdit.ClickButton;
end;

function TTyEditButtonButton.GetEnabled: Boolean;
begin
  Result := FEdit.FButtonEnabled;
end;

procedure TTyEditButtonButton.SetEnabled(AValue: Boolean);
begin
  FEdit.SetButtonEnabled(AValue);
end;

function TTyEditButtonButton.GetVisible: Boolean;
begin
  Result := FEdit.FButtonVisible;
end;

procedure TTyEditButtonButton.SetVisible(AValue: Boolean);
begin
  FEdit.SetButtonVisible(AValue);
end;

function TTyEditButtonButton.GetCaption: TCaption;
begin
  Result := FEdit.ButtonCaption;
end;

procedure TTyEditButtonButton.SetCaption(const AValue: TCaption);
begin
  FEdit.ButtonCaption := AValue;
end;

function TTyEditButtonButton.GetHint: TTranslateString;
begin
  Result := FEdit.ButtonHint;
end;

procedure TTyEditButtonButton.SetHint(const AValue: TTranslateString);
begin
  FEdit.ButtonHint := AValue;
end;

function TTyEditButtonButton.GetWidth: Integer;
begin
  Result := FEdit.ButtonWidth;
end;

procedure TTyEditButtonButton.SetWidth(AValue: Integer);
begin
  FEdit.ButtonWidth := AValue;
end;

function TTyEditButtonButton.GetCursor: TCursor;
begin
  Result := FEdit.ButtonCursor;
end;

procedure TTyEditButtonButton.SetCursor(AValue: TCursor);
begin
  FEdit.ButtonCursor := AValue;
end;

function TTyEditButtonButton.GetFlat: Boolean;
begin
  Result := FEdit.Flat;
end;

procedure TTyEditButtonButton.SetFlat(AValue: Boolean);
begin
  FEdit.Flat := AValue;
end;

function TTyEditButtonButton.GetImages: TCustomImageList;
begin
  Result := FEdit.Images;
end;

procedure TTyEditButtonButton.SetImages(AValue: TCustomImageList);
begin
  FEdit.Images := AValue;
end;

function TTyEditButtonButton.GetImageIndex: Integer;
begin
  Result := FEdit.ImageIndex;
end;

procedure TTyEditButtonButton.SetImageIndex(AValue: Integer);
begin
  FEdit.ImageIndex := AValue;
end;

function TTyEditButtonButton.GetImageName: string;
begin
  Result := FEdit.ImageName;
end;

procedure TTyEditButtonButton.SetImageName(const AValue: string);
begin
  FEdit.ImageName := AValue;
end;

{ TTyEditSecondButton }

constructor TTyEditSecondButton.Create(AEdit: TTyCustomEditButton);
begin
  inherited Create;
  FEdit := AEdit;
  { Hosted by the edit: the edit's Notification reaches it, and the edit hands it the list. }
  FImageRef := TTyImageRef.Create(AEdit, @AEdit.ImageRefChanged);
  FCursor := crDefault;
  FEnabled := True;
  FPlacement := sbpOpposite;
  FVisible := False;
  FWidth := 0;
end;

destructor TTyEditSecondButton.Destroy;
begin
  FreeAndNil(FImageRef);
  inherited Destroy;
end;

function TTyEditSecondButton.GetOwner: TPersistent;
begin
  Result := FEdit;
end;

procedure TTyEditSecondButton.Assign(Source: TPersistent);
var
  src: TTyEditSecondButton;
begin
  if Source is TTyEditSecondButton then
  begin
    src := TTyEditSecondButton(Source);
    FCaption := src.FCaption;
    FCursor := src.FCursor;
    FEnabled := src.FEnabled;
    FHint := src.FHint;
    FPlacement := src.FPlacement;
    FVisible := src.FVisible;
    FWidth := src.FWidth;
    DropDownMenu := src.FDropDownMenu;
    if src.ImageName <> '' then ImageName := src.ImageName
    else ImageIndex := src.ImageIndex;
    FEdit.ReservesChanged;
  end
  else
    inherited Assign(Source);
end;

procedure TTyEditSecondButton.Click;
begin
  FEdit.ClickSecondButton;
end;

procedure TTyEditSecondButton.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  FEdit.ReservesChanged;   // the auto width follows the caption
end;

procedure TTyEditSecondButton.SetDropDownMenu(AValue: TTyPopupMenu);
begin
  if FDropDownMenu = AValue then Exit;
  if FDropDownMenu <> nil then FDropDownMenu.RemoveFreeNotification(FEdit);
  FDropDownMenu := AValue;
  if FDropDownMenu <> nil then FDropDownMenu.FreeNotification(FEdit);
end;

procedure TTyEditSecondButton.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then Exit;
  FEnabled := AValue;
  if (not AValue) and (FEdit.FHotPart = ebpSecond) then FEdit.FHotPart := ebpNone;
  FEdit.Invalidate;
end;

procedure TTyEditSecondButton.SetPlacement(AValue: TTyEditSecondButtonPlacement);
begin
  if FPlacement = AValue then Exit;
  FPlacement := AValue;
  FEdit.ReservesChanged;
end;

procedure TTyEditSecondButton.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then Exit;
  FVisible := AValue;
  if (not AValue) and (FEdit.FHotPart = ebpSecond) then FEdit.FHotPart := ebpNone;
  FEdit.ReservesChanged;
end;

procedure TTyEditSecondButton.SetWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FWidth = AValue then Exit;
  FWidth := AValue;
  FEdit.ReservesChanged;
end;

function TTyEditSecondButton.GetImageName: string;
begin
  Result := FImageRef.ImageName;
end;

procedure TTyEditSecondButton.SetImageName(const AValue: string);
begin
  FImageRef.ImageName := AValue;
end;

function TTyEditSecondButton.GetImageIndex: Integer;
begin
  Result := FImageRef.ImageIndex;
end;

procedure TTyEditSecondButton.SetImageIndex(AValue: Integer);
begin
  FImageRef.ImageIndex := AValue;
end;

function TTyEditSecondButton.ImageIndexIsStored: Boolean;
begin
  Result := FImageRef.IndexIsStored;
end;

{ TTyCustomEditButton }

constructor TTyCustomEditButton.Create(AOwner: TComponent);
begin
  { Before inherited: a paint during construction asks what the buttons show. }
  FButton := TTyEditButtonButton.Create(Self);
  FImageRef := TTyImageRef.Create(Self, @ImageRefChanged);
  FSecond := TTyEditSecondButton.Create(Self);
  FButtonVisible := True;   // before inherited too: the reserve is asked while the edit is built
  FLayout := taLeftJustify;
  inherited Create(AOwner);
  FButtonCaption := '';
  FButtonWidth := 0;
  FButtonHint := '';
  FButtonCursor := crDefault;
  FButtonOnlyWhenFocused := False;
  FButtonEnabled := True;
  FDirectInput := True;
  FFocusOnButtonClick := False;
  FFlat := False;
  FSpacing := 0;
end;

destructor TTyCustomEditButton.Destroy;
begin
  FImageRef.Unlink;
  FSecond.FImageRef.Unlink;
  inherited Destroy;
  FreeAndNil(FImageRef);
  FreeAndNil(FSecond);
  FreeAndNil(FButton);
end;

procedure TTyCustomEditButton.ReadState(Reader: TReader);
var
  retired: TTyRetiredPaths;
begin
  retired := TTyRetiredPaths.Create(Reader, Self, ['NumGlyphs', 'Glyph', 'ImageWidth']);
  try
    inherited ReadState(Reader);
  finally
    retired.Free;
  end;
end;

procedure TTyCustomEditButton.Loaded;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);
end;

procedure TTyCustomEditButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  { Both references let go of a list that goes before either reports the change: the first
    one's report lays the field out, which asks the second what it draws -- from the list
    being freed. }
  FDroppingList := True;
  try
    if FImageRef <> nil then FImageRef.Notification(AComponent, Operation);
    if (FSecond <> nil) and (FSecond.FImageRef <> nil) then
      FSecond.FImageRef.Notification(AComponent, Operation);
  finally
    FDroppingList := False;
  end;
  if (Operation = opRemove) and (AComponent is TCustomImageList)
     and not (csDestroying in ComponentState) then
    ReservesChanged;
  if (FSecond <> nil) and (Operation = opRemove) and (AComponent = FSecond.FDropDownMenu) then
    FSecond.FDropDownMenu := nil;
  if (Operation = opRemove) and (AComponent = FDropDownMenu) then
    FDropDownMenu := nil;
end;

{ ---- properties ---- }

procedure TTyCustomEditButton.SetButtonCaption(const AValue: TCaption);
begin
  if FButtonCaption = AValue then Exit;
  FButtonCaption := AValue;
  ReservesChanged;   // the auto width follows the caption
end;

procedure TTyCustomEditButton.SetButtonWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FButtonWidth = AValue then Exit;
  FButtonWidth := AValue;
  ReservesChanged;
end;

procedure TTyCustomEditButton.SetButtonCursor(AValue: TCursor);
begin
  if FButtonCursor = AValue then Exit;
  FButtonCursor := AValue;
end;

procedure TTyCustomEditButton.SetButtonOnlyWhenFocused(AValue: Boolean);
begin
  if FButtonOnlyWhenFocused = AValue then Exit;
  FButtonOnlyWhenFocused := AValue;
  ReservesChanged;
end;

procedure TTyCustomEditButton.SetButtonEnabled(AValue: Boolean);
begin
  if FButtonEnabled = AValue then Exit;
  FButtonEnabled := AValue;
  if (not AValue) and (FHotPart = ebpMain) then FHotPart := ebpNone;
  Invalidate;
end;

procedure TTyCustomEditButton.SetButtonVisible(AValue: Boolean);
begin
  if FButtonVisible = AValue then Exit;
  FButtonVisible := AValue;
  if (not AValue) and (FHotPart = ebpMain) then FHotPart := ebpNone;
  ReservesChanged;
end;

procedure TTyCustomEditButton.SetDropDownMenu(AValue: TTyPopupMenu);
begin
  if FDropDownMenu = AValue then Exit;
  if FDropDownMenu <> nil then FDropDownMenu.RemoveFreeNotification(Self);
  FDropDownMenu := AValue;
  if FDropDownMenu <> nil then FDropDownMenu.FreeNotification(Self);
end;

procedure TTyCustomEditButton.SetFlat(AValue: Boolean);
begin
  if FFlat = AValue then Exit;
  FFlat := AValue;
  Invalidate;
end;

procedure TTyCustomEditButton.SetLayout(AValue: TLeftRight);
begin
  if FLayout = AValue then Exit;
  FLayout := AValue;
  ReservesChanged;
end;

procedure TTyCustomEditButton.SetSpacing(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FSpacing = AValue then Exit;
  FSpacing := AValue;
  ReservesChanged;
end;

procedure TTyCustomEditButton.SetSecondButton(AValue: TTyEditSecondButton);
begin
  FSecond.Assign(AValue);
end;

function TTyCustomEditButton.GetImages: TCustomImageList;
begin
  Result := FImageRef.Images;
end;

procedure TTyCustomEditButton.SetImages(AValue: TCustomImageList);
begin
  FImageRef.Images := AValue;
  { One list for both buttons, as VCL TButtonedEdit's: the second takes what the main one
    accepted (a refused list is refused once). }
  FSecond.FImageRef.Images := FImageRef.Images;
end;

function TTyCustomEditButton.GetImageName: string;
begin
  Result := FImageRef.ImageName;
end;

procedure TTyCustomEditButton.SetImageName(const AValue: string);
begin
  FImageRef.ImageName := AValue;
end;

function TTyCustomEditButton.GetImageIndex: Integer;
begin
  Result := FImageRef.ImageIndex;
end;

procedure TTyCustomEditButton.SetImageIndex(AValue: Integer);
begin
  FImageRef.ImageIndex := AValue;
end;

function TTyCustomEditButton.ImageIndexIsStored: Boolean;
begin
  Result := FImageRef.IndexIsStored;
end;

procedure TTyCustomEditButton.ImageRefChanged(Sender: TObject);
begin
  if FDroppingList then Exit;   // Notification reports it once both have let go
  ReservesChanged;   // an image coming or going changes the auto width
end;

{ ---- geometry ---- }

function TTyCustomEditButton.FieldButtonWidth: Integer;
begin
  Result := ActiveController.Metric('--field-button-width', TyFieldButtonWidth);
end;

function TTyCustomEditButton.ThemeButtonWidth: Integer;
begin
  Result := FieldButtonWidth;
end;

function TTyCustomEditButton.StockContentWidth(AImageRef: TTyImageRef; const ACaption: TCaption;
  APPI: Integer): Integer;
var
  S: TTyStyleSet;
begin
  if APPI <= 0 then APPI := 96;
  if AImageRef.DrawnIndex >= 0 then
    Exit(MulDiv(TyEditButtonIconSize, APPI, 96));   // PaintButtonContent's largest icon
  if ACaption <> '' then
  begin
    S := CurrentStyle;
    Exit(TyMeasureRenderedTextWidth(ACaption, S.FontName, ResolveFontSize(S),
      S.FontWeight, APPI));
  end;
  Result := 0;   // the ellipsis: a mark like a chevron, sized to the theme's width
end;

function TTyCustomEditButton.ButtonContentWidth(APPI: Integer): Integer;
begin
  Result := StockContentWidth(FImageRef, FButtonCaption, APPI);
end;

function TTyCustomEditButton.SecondButtonContentWidth(APPI: Integer): Integer;
begin
  Result := StockContentWidth(FSecond.FImageRef, FSecond.FCaption, APPI);
end;

function TTyCustomEditButton.PartWidthPx(APart: TTyEditButtonPart; APPI: Integer): Integer;
var
  content, setW, themeW: Integer;
  S: TTyStyleSet;
begin
  if APPI <= 0 then APPI := 96;
  case APart of
    ebpMain:
      begin
        setW := FButtonWidth;
        themeW := ThemeButtonWidth;
      end;
    ebpSecond:
      begin
        setW := FSecond.FWidth;
        themeW := FieldButtonWidth;
      end;
  else
    Exit(0);
  end;
  if setW > 0 then
    Result := MulDiv(setW, APPI, 96)
  else
  begin
    Result := MulDiv(themeW, APPI, 96);
    { The theme's width is cut for a chevron or a spin arrow. Content of the button's own -- an
      icon, a caption -- gets the inset the field gives its text, its horizontal padding, on
      both sides: an icon at 168 PPI nearly filled the 18 px column and sat on the frame. }
    if APart = ebpMain then content := ButtonContentWidth(APPI)
    else content := SecondButtonContentWidth(APPI);
    if content > 0 then
    begin
      S := CurrentStyle;
      content := content + MulDiv(S.Padding.Left, APPI, 96) + MulDiv(S.Padding.Right, APPI, 96);
      if content > Result then Result := content;
    end;
  end;
  if Result < 0 then Result := 0;
end;

function TTyCustomEditButton.ButtonWidthPx(APPI: Integer): Integer;
begin
  Result := PartWidthPx(ebpMain, APPI);
end;

function TTyCustomEditButton.SecondButtonWidthPx(APPI: Integer): Integer;
begin
  Result := PartWidthPx(ebpSecond, APPI);
end;

function TTyCustomEditButton.ButtonShown: Boolean;
begin
  Result := FButtonVisible and ((not FButtonOnlyWhenFocused) or InFocusVisit
    or (csDesigning in ComponentState));
end;

function TTyCustomEditButton.SecondButtonShown: Boolean;
begin
  Result := FSecond.FVisible;
end;

function TTyCustomEditButton.ButtonUsable: Boolean;
begin
  Result := IsEnabled and FButtonEnabled and FButtonVisible and not ReadOnly;
end;

function TTyCustomEditButton.SecondButtonUsable: Boolean;
begin
  Result := IsEnabled and FSecond.FEnabled and SecondButtonShown and not ReadOnly;
end;

function TTyCustomEditButton.PartShown(APart: TTyEditButtonPart): Boolean;
begin
  case APart of
    ebpMain: Result := ButtonShown;
    ebpSecond: Result := SecondButtonShown;
  else
    Result := False;
  end;
end;

function TTyCustomEditButton.PartUsable(APart: TTyEditButtonPart): Boolean;
begin
  case APart of
    ebpMain: Result := ButtonUsable;
    ebpSecond: Result := SecondButtonUsable;
  else
    Result := False;
  end;
end;

function TTyCustomEditButton.PartOnRight(APart: TTyEditButtonPart): Boolean;
begin
  Result := FLayout <> taRightJustify;   // the main button's side
  if (APart = ebpSecond) and (FSecond.FPlacement = sbpOpposite) then Result := not Result;
end;

function TTyCustomEditButton.SideHasSecondButton(ARight: Boolean): Boolean;
begin
  Result := SecondButtonShown and (PartOnRight(ebpSecond) = ARight);
end;

function TTyCustomEditButton.SideReserve(ARight: Boolean; APPI: Integer): Integer;
var
  p: TTyEditButtonPart;
  any: Boolean;
begin
  Result := 0;
  any := False;
  for p := ebpMain to ebpSecond do
    if PartShown(p) and (PartOnRight(p) = ARight) then
    begin
      Inc(Result, PartWidthPx(p, APPI));
      any := True;
    end;
  if any then Inc(Result, MulDiv(FSpacing, APPI, 96));
end;

function TTyCustomEditButton.RightReserve(APPI: Integer): Integer;
begin
  Result := SideReserve(True, APPI);
end;

function TTyCustomEditButton.LeftReserve(APPI: Integer): Integer;
begin
  Result := SideReserve(False, APPI);
end;

function TTyCustomEditButton.PartRect(APart: TTyEditButtonPart; APPI: Integer): TRect;
var
  w, outer: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if not PartShown(APart) then Exit;
  w := PartWidthPx(APart, APPI);
  if w <= 0 then Exit;
  { The main button is at the field's edge; the second one beside it is next in from it. }
  outer := 0;
  if (APart = ebpSecond) and (FSecond.FPlacement = sbpBeside) and ButtonShown then
    outer := ButtonWidthPx(APPI);
  { The full height, as the spin buttons' column: the painted button is the clickable one. }
  if PartOnRight(APart) then
    Result := Rect(ClientWidth - outer - w, 0, ClientWidth - outer, ClientHeight)
  else
    Result := Rect(outer, 0, outer + w, ClientHeight);
end;

function TTyCustomEditButton.ButtonRect(APPI: Integer): TRect;
begin
  Result := PartRect(ebpMain, APPI);
end;

function TTyCustomEditButton.SecondButtonRect(APPI: Integer): TRect;
begin
  Result := PartRect(ebpSecond, APPI);
end;

function TTyCustomEditButton.PartAt(X, Y: Integer): TTyEditButtonPart;
var
  ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  if PtInRect(PartRect(ebpMain, ppi), Point(X, Y)) then Result := ebpMain
  else if PtInRect(PartRect(ebpSecond, ppi), Point(X, Y)) then Result := ebpSecond
  else Result := ebpNone;
end;

function TTyCustomEditButton.PointInWidget(X, Y: Integer): Boolean;
begin
  Result := PartAt(X, Y) <> ebpNone;
end;

function TTyCustomEditButton.ZoneCursor: TCursor;
begin
  if FCursorPart = ebpSecond then Result := FSecond.FCursor else Result := FButtonCursor;
  if Result = crDefault then Result := crArrow;
end;

function TTyCustomEditButton.UserInputLocked: Boolean;
begin
  Result := (inherited UserInputLocked) or not FDirectInput;
end;

function TTyCustomEditButton.PartHint(APart: TTyEditButtonPart): TTranslateString;
begin
  case APart of
    ebpMain: Result := FButtonHint;
    ebpSecond: Result := FSecond.FHint;
  else
    Result := '';
  end;
end;

function TTyCustomEditButton.PartHintText(APart: TTyEditButtonPart): string;
begin
  if PartHint(APart) <> '' then Result := GetShortHint(PartHint(APart))
  else Result := GetShortHint(Hint);
end;

function TTyCustomEditButton.PartMenu(APart: TTyEditButtonPart): TTyPopupMenu;
begin
  case APart of
    ebpMain: Result := FDropDownMenu;
    ebpSecond: Result := FSecond.FDropDownMenu;
  else
    Result := nil;
  end;
end;

{ ---- the click ---- }

function TTyCustomEditButton.ButtonClicksOnPress: Boolean;
begin
  Result := False;
end;

function TTyCustomEditButton.PartClicksOnPress(APart: TTyEditButtonPart): Boolean;
begin
  { A button that opens a menu opens it on the press, as a drop-down does. }
  Result := PartMenu(APart) <> nil;
  if (not Result) and (APart = ebpMain) then Result := ButtonClicksOnPress;
end;

procedure TTyCustomEditButton.ButtonClick;
begin
  if Assigned(FOnButtonClick) then FOnButtonClick(Self);
end;

procedure TTyCustomEditButton.SecondButtonClick;
begin
  if Assigned(FOnSecondButtonClick) then FOnSecondButtonClick(Self);
end;

function TTyCustomEditButton.HasOwnButtonContent: Boolean;
begin
  Result := (FImageRef.DrawnIndex >= 0) or (FButtonCaption <> '');
end;

function TTyCustomEditButton.HasOwnSecondButtonContent: Boolean;
begin
  Result := (FSecond.FImageRef.DrawnIndex >= 0) or (FSecond.FCaption <> '');
end;

procedure TTyCustomEditButton.PopupButtonMenu(AMenu: TTyPopupMenu; const AButtonRect: TRect);
var
  p: TPoint;
begin
  if (AMenu = nil) or not HandleAllocated then Exit;
  AMenu.PopupComponent := Self;
  if IsRightToLeft then p := ClientToScreen(Point(AButtonRect.Right, Height))
  else p := ClientToScreen(Point(AButtonRect.Left, Height));
  AMenu.PopUp(p.X, p.Y);
end;

procedure TTyCustomEditButton.ClickPart(APart: TTyEditButtonPart);
var
  menu: TTyPopupMenu;
begin
  if not PartUsable(APart) then Exit;
  if APart = ebpMain then ButtonClick else SecondButtonClick;
  if csDestroying in ComponentState then Exit;
  menu := PartMenu(APart);
  if (menu <> nil) and PartShown(APart) then
  begin
    { The menu is open now, or has been: the button is not held under it. Its release stays the
      button's, so the text does not take it. }
    if FBtnHeld then
    begin
      FBtnHeld := False;
      FBtnHeldInside := False;
      Invalidate;
    end;
    PopupButtonMenu(menu, PartRect(APart, Font.PixelsPerInch));
    if csDestroying in ComponentState then Exit;
  end;
  { After the handler, as LCL's BuddyClick: a handler that opened a dialog has closed it by
    now, and the text it wrote is what gets selected. }
  if FFocusOnButtonClick then
  begin
    try
      if CanFocus then SetFocus;
    except
      // headless / not yet parented: no focus to give
    end;
    if AutoSelect then SelectAll else SelStart := MaxInt;   // LCL's FocusAndMaybeSelectAll
  end;
end;

procedure TTyCustomEditButton.ClickButton;
begin
  ClickPart(ebpMain);
end;

procedure TTyCustomEditButton.ClickSecondButton;
begin
  ClickPart(ebpSecond);
end;

procedure TTyCustomEditButton.SetHotPart(AValue: TTyEditButtonPart);
begin
  if FHotPart = AValue then Exit;
  FHotPart := AValue;
  Invalidate;
end;

procedure TTyCustomEditButton.CancelButtonPress;
begin
  if (FPressPart <> ebpNone) or FBtnHeld or FBtnHeldInside then Invalidate;
  FPressPart := ebpNone;
  FBtnHeld := False;
  FBtnHeldInside := False;
end;

procedure TTyCustomEditButton.WMCancelMode(var Message: TLMessage);
begin
  inherited;
  CancelButtonPress;
end;

function TTyCustomEditButton.LeftButtonIsDown: Boolean;
begin
  Result := GetKeyState(VK_LBUTTON) < 0;
end;

procedure TTyCustomEditButton.HintZoneChanged;
begin
  Application.CancelHint;
end;

procedure TTyCustomEditButton.Click;
begin
  if FPressPart <> ebpNone then Exit;   // LCL's WMLButtonUp clicks before MouseUp runs
  inherited Click;
end;

procedure TTyCustomEditButton.DblClick;
begin
  if FPressPart <> ebpNone then Exit;
  inherited DblClick;
end;

procedure TTyCustomEditButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  focusPress: Boolean;
  part: TTyEditButtonPart;
begin
  { Every press starts afresh: a press whose release never came (the capture went) is over. }
  CancelButtonPress;
  focusPress := FBtnFocusPress;
  FBtnFocusPress := False;
  if not IsEnabled then Exit;
  if Button = mbLeft then
  begin
    part := PartAt(X, Y);
    { The main button came with the focus this press brought (GTK2): the press is the text's. }
    if focusPress and (part = ebpMain) then part := ebpNone;
    if part <> ebpNone then
    begin
      { The button's press, usable or not: no caret, no selection, no focus, and its release
        (MouseUp) is the button's too. #159: a read-only field's button does nothing. }
      FPressPart := part;
      if PartUsable(part) then
      begin
        FBtnHeld := True;
        FBtnHeldInside := True;
        Invalidate;
        if PartClicksOnPress(part) then ClickPart(part);
      end;
      Exit;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
  FBtnFocusPress := False;   // a focus this press gave (Win32 order) is not the next press's
end;

procedure TTyCustomEditButton.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  over: TTyEditButtonPart;
  inside: Boolean;
begin
  over := PartAt(X, Y);
  FCursorPart := over;                // before inherited: it asks ZoneCursor
  inherited MouseMove(Shift, X, Y);   // the cursor over the buttons (PointInWidget / ZoneCursor)
  if not IsEnabled then Exit;
  if FBtnHeld then
  begin
    inside := over = FPressPart;
    if inside <> FBtnHeldInside then
    begin
      FBtnHeldInside := inside;   // dragged off: the button comes up, and a release there does nothing
      Invalidate;
    end;
  end;
  { Not while a text selection is being dragged across it: that gesture is the text's. Nor the
    other button while one is held. }
  if (over <> ebpNone) and PartUsable(over)
     and ((FBtnHeld and (over = FPressPart)) or not (FBtnHeld or (ssLeft in Shift))) then
    SetHotPart(over)
  else
    SetHotPart(ebpNone);
  if over <> FHintPart then
  begin
    if PartHintText(over) <> PartHintText(FHintPart) then HintZoneChanged;
    FHintPart := over;
  end;
end;

procedure TTyCustomEditButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  part: TTyEditButtonPart;
  wasPressed, inside: Boolean;
begin
  FBtnFocusPress := False;
  if (Button = mbLeft) and (FPressPart <> ebpNone) then
  begin
    part := FPressPart;
    wasPressed := FBtnHeld;
    FPressPart := ebpNone;
    FBtnHeld := False;
    FBtnHeldInside := False;
    inside := PartAt(X, Y) = part;
    Invalidate;
    if wasPressed and inside and not PartClicksOnPress(part) then ClickPart(part);
    Exit;   // the button's release: no AutoSelect of the text, as no caret was placed
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TTyCustomEditButton.MouseLeave;
begin
  inherited MouseLeave;
  SetHotPart(ebpNone);
  FHintPart := ebpNone;
  FCursorPart := ebpNone;
  if FBtnHeldInside then
  begin
    FBtnHeldInside := False;
    Invalidate;
  end;
end;

procedure TTyCustomEditButton.DoEnter;
var
  wasShown: Boolean;
begin
  wasShown := ButtonShown;
  inherited DoEnter;   // InFocusVisit from here on
  if FButtonOnlyWhenFocused then ReservesChanged;
  { LCL-GTK2 focuses the control before the press reaches it: a button that appears with this
    focus would sit under a press meant for the text. That press is the text's. A button that
    was there all along is the button's, as on Win32. }
  FBtnFocusPress := (not wasShown) and ButtonShown and LeftButtonIsDown;
end;

procedure TTyCustomEditButton.DoExit;
begin
  FBtnFocusPress := False;
  inherited DoExit;
  if FButtonOnlyWhenFocused then
  begin
    if FHotPart = ebpMain then SetHotPart(ebpNone);
    ReservesChanged;
  end;
end;

procedure TTyCustomEditButton.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  part: TTyEditButtonPart;
  r: TRect;
  ppi, x0, x1: Integer;
  p: TTyEditButtonPart;
begin
  info := PHintInfo(Message.LParam);
  inherited;
  if (info = nil) or ((FButtonHint = '') and (FSecond.FHint = '')) then Exit;
  { A button's own hint over the button, the control's elsewhere; the rectangle ends where the
    answer changes, so crossing onto or off a button asks again. }
  ppi := Font.PixelsPerInch;
  part := PartAt(info^.CursorPos.X, info^.CursorPos.Y);
  if part <> ebpNone then
  begin
    if PartHint(part) <> '' then
      info^.HintStr := GetShortHint(PartHint(part));   // 'Short|Long', as LCL's
    info^.CursorRect := PartRect(part, ppi);
  end
  else
  begin
    { The text's side: between the buttons on the left and those on the right. }
    x0 := 0;
    x1 := ClientWidth;
    for p := ebpMain to ebpSecond do
    begin
      r := PartRect(p, ppi);
      if IsRectEmpty(r) then Continue;
      if PartOnRight(p) then
      begin
        if r.Left < x1 then x1 := r.Left;
      end
      else if r.Right > x0 then x0 := r.Right;
    end;
    info^.CursorRect := Rect(x0, 0, x1, ClientHeight);
  end;
end;

{ ---- paint ---- }

function TTyCustomEditButton.PartStates(APart: TTyEditButtonPart): TTyStateSet;
begin
  if not PartUsable(APart) then
    Result := [tysDisabled]
  else if FBtnHeld and FBtnHeldInside and (FPressPart = APart) then
    Result := [tysActive]
  else if (FHotPart = APart) and not FBtnHeld then
    Result := [tysHover]
  else
    Result := [tysNormal];
end;

function TTyCustomEditButton.ButtonStates: TTyStateSet;
begin
  Result := PartStates(ebpMain);
end;

function TTyCustomEditButton.SecondButtonStates: TTyStateSet;
begin
  Result := PartStates(ebpSecond);
end;

procedure TTyCustomEditButton.PaintTrailing(APainter: TTyPainter; const AZone: TRect;
  const AStyle: TTyStyleSet);
begin
  PaintSide(APainter, AZone, AStyle, True);
end;

procedure TTyCustomEditButton.PaintLeading(APainter: TTyPainter; const AZone: TRect;
  const AStyle: TTyStyleSet);
begin
  PaintSide(APainter, AZone, AStyle, False);
end;

procedure TTyCustomEditButton.PaintSide(APainter: TTyPainter; const AZone: TRect;
  const AStyle: TTyStyleSet; ARight: Boolean);
var
  p: TTyEditButtonPart;
  outer, w: Integer;
  atEdge: Boolean;
begin
  if AZone.Right <= AZone.Left then Exit;
  { The zone the painter was given is the buttons plus Spacing, flush to the field's edge: the
    main button is the outermost, a second one beside it is next in (PartRect). }
  if ARight then outer := AZone.Right else outer := AZone.Left;
  atEdge := True;
  for p := ebpMain to ebpSecond do
    if PartShown(p) and (PartOnRight(p) = ARight) then
    begin
      w := PartWidthPx(p, APainter.PPI);
      if w <= 0 then Continue;
      PaintPart(p, APainter, AZone, AStyle, outer, w, atEdge, ARight);
      if ARight then Dec(outer, w) else Inc(outer, w);
      atEdge := False;
    end;
end;

procedure TTyCustomEditButton.PaintPart(APart: TTyEditButtonPart; APainter: TTyPainter;
  const AZone: TRect; const AStyle: TTyStyleSet; AOuter, AWidth: Integer;
  AAtEdge, ARight: Boolean);
var
  bw, padT, padB: Integer;
  col, inner, content: TRect;
  st: TTyStateSet;
  ink: TTyColor;
  frame, btn: TTyStyleSet;
  corners: TTyCorners;
  line: Integer;
  divider, face: TRect;
  lineFill: TTyFill;
  bevel: Boolean;
begin
  bevel := False;
  padT := APainter.Scale(AStyle.Padding.Top);
  padB := APainter.Scale(AStyle.Padding.Bottom);
  bw := TyFieldFrameInsetPx(APainter, AStyle);
  { The column, grown back to the field's full height (PartRect) from the zone the painter was
    given, which stops a padding short of the top and bottom. The fill stays inside the frame,
    border and focus ring both, and is rounded only at the field's own corners: a button at the
    field's edge has two there, one beside another has none. }
  if ARight then
  begin
    col := Rect(AOuter - AWidth, AZone.Top - padT, AOuter, AZone.Bottom + padB);
    if AAtEdge then
      inner := Rect(col.Left - 1, col.Top + bw, AZone.Right - bw, col.Bottom - bw)
    else
      inner := Rect(col.Left - 1, col.Top + bw, col.Right + 1, col.Bottom - bw);
  end
  else
  begin
    col := Rect(AOuter, AZone.Top - padT, AOuter + AWidth, AZone.Bottom + padB);
    if AAtEdge then
      inner := Rect(AZone.Left + bw, col.Top + bw, col.Right + 1, col.Bottom - bw)
    else
      inner := Rect(col.Left - 1, col.Top + bw, col.Right + 1, col.Bottom - bw);
  end;
  st := PartStates(APart);
  if FFlat and (st = [tysNormal]) then
    ink := AStyle.TextColor                     // flat at rest: nothing filled, the field's ink
  else if (not IsEnabled) and FFlat then
    ink := AStyle.TextColor                     // the whole field is disabled: its disabled ink
  else if FFlat and (st = [tysDisabled]) then
    ink := TyFieldButtonStyle(ActiveController, [tysDisabled]).TextColor
  else
  begin
    { A skin whose button is a 3D bevel (classic: bevel3d at rest and hovered, inset3d pressed)
      gets that skin's button, not flat, inside the well: face and bevel through
      TyFillSubElement, the routine its scroll-bar thumbs and switch knobs are drawn by. Flat
      stays a fill. Every other skin: the face fill, the spin buttons' look. }
    btn := TyFieldButtonStyle(ActiveController, st);
    frame := TyFrameStyle(btn, corners);
    bevel := (not FFlat) and TyBorderVisible(frame) and (frame.BorderStyle in [tbsOutset, tbsInset]);
    if bevel then
    begin
      if IntersectRect(face, col, inner) then
        TyFillSubElement(APainter, face, btn, TyUniformCorners(0));
      ink := btn.TextColor;
    end
    else
      ink := TyFillFieldButton(APainter, ActiveController, col, inner, AStyle, st);
  end;
  { Not flat: the face is also parted from the text (or from the button beside it) by a
    hairline in the field's border colour -- in a theme whose button face is the field's own
    white it is what makes the button a button. A 3D well (classic) has no such colour; there
    the grey face does it, and a bevelled button needs none. }
  if (not FFlat) and not bevel then
  begin
    frame := TyFrameStyle(AStyle, corners);
    if TyBorderVisible(frame) and (frame.BorderStyle = tbsSolid) then
    begin
      line := APainter.Scale(1);
      if line < 1 then line := 1;
      if ARight then
        divider := Rect(col.Left, inner.Top, col.Left + line, inner.Bottom)
      else
        divider := Rect(col.Right - line, inner.Top, col.Right, inner.Bottom);
      lineFill := Default(TTyFill);
      lineFill.Kind := tfkSolid;
      lineFill.Color := frame.BorderColor;
      APainter.FillBackground(divider, lineFill, 0);
    end;
  end;
  { The content between the field's paddings, over the whole column (a chevron sits exactly
    where TTyComboEdit always drew it). }
  content := Rect(col.Left, AZone.Top, col.Right, AZone.Bottom);
  if APart = ebpMain then
    PaintButtonContent(APainter, content, AStyle, ink)
  else
    PaintSecondButtonContent(APainter, content, AStyle, ink);
end;

procedure TTyCustomEditButton.PaintStockContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor; AImageRef: TTyImageRef;
  const ACaption: TCaption; ADisabled: Boolean);
var
  idx, side, sz, i: Integer;
  bmp: TBGRABitmap;
  d, gap, cx, cy: Double;
begin
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  idx := AImageRef.DrawnIndex;
  if idx >= 0 then
  begin
    { The image of the list, at the button's size less a pixel each side and never larger than
      the 16 px an LCL TEditButton glyph is; faded on a button that does not respond, unless
      the list draws it in the ink (which is already the disabled ink then). }
    side := ARect.Right - ARect.Left;
    if ARect.Bottom - ARect.Top < side then side := ARect.Bottom - ARect.Top;
    sz := side - 2 * APainter.Scale(1);
    if sz > APainter.Scale(TyEditButtonIconSize) then sz := APainter.Scale(TyEditButtonIconSize);
    if sz < 1 then sz := 1;
    bmp := TyRenderImageScaled(APainter, AImageRef.Images, idx, sz, ADisabled, AInk);
    if bmp <> nil then
    try
      APainter.DrawGlyphBitmap(ARect, bmp);
    finally
      bmp.Free;
    end;
    Exit;
  end;
  if ACaption <> '' then
  begin
    APainter.DrawText(ARect, ACaption, AStyle.FontName, ResolveFontSize(AStyle),
      AStyle.FontWeight, AInk, taCenter, tlCenter, True);
    Exit;
  end;
  { The ellipsis: three dots drawn as paths, so it never depends on a font having the glyph. }
  d := APainter.ScaleF(2);
  if d < 1.5 then d := 1.5;
  gap := APainter.ScaleF(2);
  cx := (ARect.Left + ARect.Right) / 2;
  cy := (ARect.Top + ARect.Bottom) / 2;
  APainter.BeginPath;
  for i := -1 to 1 do
    APainter.CirclePath(cx + i * (d + gap), cy, d / 2);
  APainter.FillPath(AInk);
end;

procedure TTyCustomEditButton.PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
begin
  PaintStockContent(APainter, ARect, AStyle, AInk, FImageRef, FButtonCaption, not ButtonUsable);
end;

procedure TTyCustomEditButton.PaintSecondButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
begin
  PaintStockContent(APainter, ARect, AStyle, AInk, FSecond.FImageRef, FSecond.FCaption,
    not SecondButtonUsable);
end;

end.
