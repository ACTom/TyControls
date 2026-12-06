unit tyControls.EditButton;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, Forms, LCLType, LCLIntf, LMessages, ImgList,
  BGRABitmap,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.Edit, tyControls.ImageDraw;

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

  { The pictures TyDrawEditButtonIcon draws: a file (TTyFileNameEdit) and a folder
    (TTyDirectoryEdit). }
  TTyEditButtonIcon = (ebiFile, ebiFolder);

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

    Extensible the usual way: ButtonClick (fires OnButtonClick) and PaintButtonContent (an
    image, else the caption, else an ellipsis) are virtual, and so are the button's theme width
    and whether it fires on the press -- TTyCustomComboEdit is this control with a drop
    chevron that fires on the press. Theme: 'TyEdit' for the field, 'TyButton' for the
    button's fill and ink; no keys of its own. }
  TTyCustomEditButton = class(TTyCustomEdit)
  private
    FButton: TTyEditButtonButton;
    FImageRef: TTyImageRef;
    FButtonCaption: TCaption;
    FButtonWidth: Integer;
    FButtonHint: TTranslateString;
    FButtonCursor: TCursor;
    FButtonOnlyWhenFocused: Boolean;
    FButtonEnabled: Boolean;
    FButtonVisible: Boolean;
    FDirectInput: Boolean;
    FFocusOnButtonClick: Boolean;
    FFlat: Boolean;
    FLayout: TLeftRight;
    FSpacing: Integer;
    FOnButtonClick: TNotifyEvent;
    { The focus came in with the left button held and brought the button with it (GTK2 focuses
      before the press arrives): that press is the text's. Cleared by the next press. }
    FBtnFocusPress: Boolean;
    FBtnOverForHint: Boolean;  // the pointer was over the button at the last move (the hint's side)
    FBtnHot: Boolean;          // the pointer is over a usable button
    FBtnPressOnButton: Boolean;// the left button went down on the button (usable or not), not yet up
    FBtnHeld: Boolean;      // ...and the button took it: it is held
    FBtnHeldInside: Boolean;  // ...and the pointer is still over it (the pressed look, the click)
    procedure SetButtonCaption(const AValue: TCaption);
    procedure SetButtonWidth(AValue: Integer);
    procedure SetButtonCursor(AValue: TCursor);
    procedure SetButtonOnlyWhenFocused(AValue: Boolean);
    procedure SetButtonEnabled(AValue: Boolean);
    procedure SetButtonVisible(AValue: Boolean);
    procedure SetFlat(AValue: Boolean);
    procedure SetLayout(AValue: TLeftRight);
    procedure SetSpacing(AValue: Integer);
    function GetImages: TCustomImageList;
    procedure SetImages(AValue: TCustomImageList);
    function GetImageName: string;
    procedure SetImageName(const AValue: string);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    function ImageIndexIsStored: Boolean;
    procedure ImageRefChanged(Sender: TObject);
    procedure SetBtnHot(AValue: Boolean);
    { The column the button takes, AZone being the reserved zone the edit hands the painter, and
      the field inside its frame there. }
    procedure PaintButton(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet);
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    { ShowModal sends it to the control holding the capture: the press is over. }
    procedure WMCancelMode(var Message: TLMessage); message LM_CANCELMODE;
    { Drops a press in progress: not held, not drawn pressed, its release not the button's. }
    procedure CancelButtonPress;
  protected
    { The button's reserve: its width plus Spacing, at the side Layout gives it, while it is
      shown (ButtonShown); 0 otherwise. }
    function RightReserve(APPI: Integer): Integer; override;
    function LeftReserve(APPI: Integer): Integer; override;
    procedure PaintTrailing(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); override;
    procedure PaintLeading(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); override;
    { The cursor gives way over the button itself, not over the Spacing beside it. }
    function PointInWidget(X, Y: Integer): Boolean; override;
    { ButtonCursor; crDefault (LCL's default) is the arrow, as over the spin buttons. }
    function ZoneCursor: TCursor; override;
    { ReadOnly, or DirectInput = False. }
    function UserInputLocked: Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    { Not for a press that began on the button: the edit's OnClick / OnDblClick are the text's. }
    procedure Click; override;
    procedure DblClick; override;
    { Whether the left mouse button is down now (GetKeyState). Virtual for a test. }
    function LeftButtonIsDown: Boolean; virtual;
    { The pointer crossed between the text and the button while they have different hints:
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
      down opens (TTyCustomComboEdit). }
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

    property ButtonCaption: TCaption read FButtonCaption write SetButtonCaption;
    { 0 = the theme's width (ThemeButtonWidth), following density; otherwise logical px. }
    property ButtonWidth: Integer read FButtonWidth write SetButtonWidth default 0;
    property ButtonHint: TTranslateString read FButtonHint write FButtonHint;
    property ButtonCursor: TCursor read FButtonCursor write SetButtonCursor default crDefault;
    property ButtonOnlyWhenFocused: Boolean read FButtonOnlyWhenFocused
      write SetButtonOnlyWhenFocused default False;
    property DirectInput: Boolean read FDirectInput write FDirectInput default True;
    property FocusOnButtonClick: Boolean read FFocusOnButtonClick write FFocusOnButtonClick default False;
    property Flat: Boolean read FFlat write SetFlat default False;
    { LCL's meaning: where the TEXT is. taLeftJustify (the default) = text left, button right;
      taRightJustify = text right, button left. }
    property Layout: TLeftRight read FLayout write SetLayout default taLeftJustify;
    { Logical px between the text area and the button. }
    property Spacing: Integer read FSpacing write SetSpacing default 0;
    property Images: TCustomImageList read GetImages write SetImages;
    property ImageName: string read GetImageName write SetImageName;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    property OnButtonClick: TNotifyEvent read FOnButtonClick write FOnButtonClick;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { What a click on the button does -- ButtonClick, then the focus when FocusOnButtonClick --
      when the button is usable (ButtonUsable). There is no key for it, as in LCL. }
    procedure ClickButton;
    { The button in client px at APPI, the field's full height; empty while it is not shown. }
    function ButtonRect(APPI: Integer): TRect;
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
    property Flat;
    property FocusOnButtonClick;
    property Images;
    property ImageName;
    property ImageIndex;
    property Layout;
    property Spacing;
    property OnButtonClick;
  end;

{ Draw AIcon in AInk, centred in ARect at the button's size (at most 16 logical px): the
  outline of Lucide's "file" / "folder" -- the icon set the library bundles -- stroked as paths
  by the painter, so it needs no font, scales cleanly and takes the button's ink in every theme
  and state. }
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
      'a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z');
  cBounds: array[TTyEditButtonIcon] of TRect = (
    (Left: 4; Top: 2; Right: 20; Bottom: 22),
    (Left: 2; Top: 3; Right: 22; Bottom: 20));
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

{ TTyCustomEditButton }

constructor TTyCustomEditButton.Create(AOwner: TComponent);
begin
  { Before inherited: a paint during construction asks what the button shows. }
  FButton := TTyEditButtonButton.Create(Self);
  FImageRef := TTyImageRef.Create(Self, @ImageRefChanged);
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
  inherited Destroy;
  FreeAndNil(FImageRef);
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
  if FImageRef <> nil then FImageRef.Notification(AComponent, Operation);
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
  if not AValue then FBtnHot := False;
  Invalidate;
end;

procedure TTyCustomEditButton.SetButtonVisible(AValue: Boolean);
begin
  if FButtonVisible = AValue then Exit;
  FButtonVisible := AValue;
  if not AValue then FBtnHot := False;
  ReservesChanged;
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

function TTyCustomEditButton.GetImages: TCustomImageList;
begin
  Result := FImageRef.Images;
end;

procedure TTyCustomEditButton.SetImages(AValue: TCustomImageList);
begin
  FImageRef.Images := AValue;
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
  if ComponentState * [csDestroying] <> [] then Exit;
  ReservesChanged;   // an image coming or going changes the auto width
end;

{ ---- geometry ---- }

function TTyCustomEditButton.ThemeButtonWidth: Integer;
begin
  Result := ActiveController.Metric('--field-button-width', TyFieldButtonWidth);
end;

function TTyCustomEditButton.ButtonContentWidth(APPI: Integer): Integer;
var
  S: TTyStyleSet;
begin
  if APPI <= 0 then APPI := 96;
  if FImageRef.DrawnIndex >= 0 then
    Exit(MulDiv(TyEditButtonIconSize, APPI, 96));   // PaintButtonContent's largest icon
  if FButtonCaption <> '' then
  begin
    S := CurrentStyle;
    Exit(TyMeasureRenderedTextWidth(FButtonCaption, S.FontName, ResolveFontSize(S),
      S.FontWeight, APPI));
  end;
  Result := 0;   // the ellipsis: a mark like a chevron, sized to the theme's width
end;

function TTyCustomEditButton.ButtonWidthPx(APPI: Integer): Integer;
var
  content: Integer;
  S: TTyStyleSet;
begin
  if APPI <= 0 then APPI := 96;
  if FButtonWidth > 0 then
    Result := MulDiv(FButtonWidth, APPI, 96)
  else
  begin
    Result := MulDiv(ThemeButtonWidth, APPI, 96);
    { The theme's width is cut for a chevron or a spin arrow. Content of the button's own -- an
      icon, a caption -- gets the inset the field gives its text, its horizontal padding, on
      both sides: an icon at 168 PPI nearly filled the 18 px column and sat on the frame. }
    content := ButtonContentWidth(APPI);
    if content > 0 then
    begin
      S := CurrentStyle;
      content := content + MulDiv(S.Padding.Left, APPI, 96) + MulDiv(S.Padding.Right, APPI, 96);
      if content > Result then Result := content;
    end;
  end;
  if Result < 0 then Result := 0;
end;

function TTyCustomEditButton.ButtonShown: Boolean;
begin
  Result := FButtonVisible and ((not FButtonOnlyWhenFocused) or InFocusVisit
    or (csDesigning in ComponentState));
end;

function TTyCustomEditButton.ButtonUsable: Boolean;
begin
  Result := IsEnabled and FButtonEnabled and FButtonVisible and not ReadOnly;
end;

function TTyCustomEditButton.RightReserve(APPI: Integer): Integer;
begin
  if (FLayout = taRightJustify) or not ButtonShown then Exit(0);
  Result := ButtonWidthPx(APPI) + MulDiv(FSpacing, APPI, 96);
end;

function TTyCustomEditButton.LeftReserve(APPI: Integer): Integer;
begin
  if (FLayout <> taRightJustify) or not ButtonShown then Exit(0);
  Result := ButtonWidthPx(APPI) + MulDiv(FSpacing, APPI, 96);
end;

function TTyCustomEditButton.ButtonRect(APPI: Integer): TRect;
var
  w: Integer;
begin
  if not ButtonShown then Exit(Rect(0, 0, 0, 0));
  w := ButtonWidthPx(APPI);
  if w <= 0 then Exit(Rect(0, 0, 0, 0));
  { The full height, as the spin buttons' column: the painted button is the clickable one. }
  if FLayout = taRightJustify then
    Result := Rect(0, 0, w, ClientHeight)
  else
    Result := Rect(ClientWidth - w, 0, ClientWidth, ClientHeight);
end;

function TTyCustomEditButton.PointInWidget(X, Y: Integer): Boolean;
begin
  Result := PtInRect(ButtonRect(Font.PixelsPerInch), Point(X, Y));
end;

function TTyCustomEditButton.ZoneCursor: TCursor;
begin
  if FButtonCursor = crDefault then Result := crArrow else Result := FButtonCursor;
end;

function TTyCustomEditButton.UserInputLocked: Boolean;
begin
  Result := (inherited UserInputLocked) or not FDirectInput;
end;

{ ---- the click ---- }

function TTyCustomEditButton.ButtonClicksOnPress: Boolean;
begin
  Result := False;
end;

procedure TTyCustomEditButton.ButtonClick;
begin
  if Assigned(FOnButtonClick) then FOnButtonClick(Self);
end;

function TTyCustomEditButton.HasOwnButtonContent: Boolean;
begin
  Result := (FImageRef.DrawnIndex >= 0) or (FButtonCaption <> '');
end;

procedure TTyCustomEditButton.ClickButton;
begin
  if not ButtonUsable then Exit;
  ButtonClick;
  { After the handler, as LCL's BuddyClick: a handler that opened a dialog has closed it by
    now, and the text it wrote is what gets selected. }
  if FFocusOnButtonClick and not (csDestroying in ComponentState) then
  begin
    try
      if CanFocus then SetFocus;
    except
      // headless / not yet parented: no focus to give
    end;
    if AutoSelect then SelectAll else SelStart := MaxInt;   // LCL's FocusAndMaybeSelectAll
  end;
end;

procedure TTyCustomEditButton.SetBtnHot(AValue: Boolean);
begin
  if FBtnHot = AValue then Exit;
  FBtnHot := AValue;
  Invalidate;
end;

procedure TTyCustomEditButton.CancelButtonPress;
begin
  if FBtnPressOnButton or FBtnHeld or FBtnHeldInside then Invalidate;
  FBtnPressOnButton := False;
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
  if FBtnPressOnButton then Exit;   // LCL's WMLButtonUp clicks before MouseUp runs
  inherited Click;
end;

procedure TTyCustomEditButton.DblClick;
begin
  if FBtnPressOnButton then Exit;
  inherited DblClick;
end;

procedure TTyCustomEditButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  focusPress: Boolean;
begin
  { Every press starts afresh: a press whose release never came (the capture went) is over. }
  CancelButtonPress;
  focusPress := FBtnFocusPress;
  FBtnFocusPress := False;
  if not IsEnabled then Exit;
  if (Button = mbLeft) and not focusPress
     and PtInRect(ButtonRect(Font.PixelsPerInch), Point(X, Y)) then
  begin
    { The button's press, usable or not: no caret, no selection, no focus, and its release
      (MouseUp) is the button's too. #159: a read-only field's button does nothing. }
    FBtnPressOnButton := True;
    if ButtonUsable then
    begin
      FBtnHeld := True;
      FBtnHeldInside := True;
      Invalidate;
      if ButtonClicksOnPress then ClickButton;
    end;
    Exit;
  end;
  inherited MouseDown(Button, Shift, X, Y);
  FBtnFocusPress := False;   // a focus this press gave (Win32 order) is not the next press's
end;

procedure TTyCustomEditButton.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  over: Boolean;
begin
  inherited MouseMove(Shift, X, Y);   // the cursor over the button (PointInWidget / ZoneCursor)
  if not IsEnabled then Exit;
  over := PtInRect(ButtonRect(Font.PixelsPerInch), Point(X, Y));
  if FBtnHeld and (over <> FBtnHeldInside) then
  begin
    FBtnHeldInside := over;   // dragged off: the button comes up, and a release there does nothing
    Invalidate;
  end;
  { Not while a text selection is being dragged across it: that gesture is the text's. }
  SetBtnHot(over and ButtonUsable and (FBtnHeld or not (ssLeft in Shift)));
  if over <> FBtnOverForHint then
  begin
    FBtnOverForHint := over;
    if (FButtonHint <> '') and (GetShortHint(FButtonHint) <> GetShortHint(Hint)) then
      HintZoneChanged;
  end;
end;

procedure TTyCustomEditButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  wasPressed, inside: Boolean;
begin
  FBtnFocusPress := False;
  if (Button = mbLeft) and FBtnPressOnButton then
  begin
    wasPressed := FBtnHeld;
    FBtnPressOnButton := False;
    FBtnHeld := False;
    FBtnHeldInside := False;
    inside := PtInRect(ButtonRect(Font.PixelsPerInch), Point(X, Y));
    Invalidate;
    if wasPressed and inside and not ButtonClicksOnPress then ClickButton;
    Exit;   // the button's release: no AutoSelect of the text, as no caret was placed
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TTyCustomEditButton.MouseLeave;
begin
  inherited MouseLeave;
  SetBtnHot(False);
  FBtnOverForHint := False;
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
    SetBtnHot(False);
    ReservesChanged;
  end;
end;

procedure TTyCustomEditButton.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  r: TRect;
begin
  info := PHintInfo(Message.LParam);
  inherited;
  if (info = nil) or (FButtonHint = '') then Exit;
  { The button's own hint over the button, the control's elsewhere; the rectangle ends where
    the answer changes, so crossing onto or off the button asks again. }
  r := ButtonRect(Font.PixelsPerInch);
  if PtInRect(r, info^.CursorPos) then
  begin
    info^.HintStr := GetShortHint(FButtonHint);   // 'Short|Long', as LCL's
    info^.CursorRect := r;
  end
  else if not IsRectEmpty(r) then
  begin
    if FLayout = taRightJustify then
      info^.CursorRect := Rect(r.Right, 0, ClientWidth, ClientHeight)
    else
      info^.CursorRect := Rect(0, 0, r.Left, ClientHeight);
  end;
end;

{ ---- paint ---- }

function TTyCustomEditButton.ButtonStates: TTyStateSet;
begin
  if not ButtonUsable then
    Result := [tysDisabled]
  else if FBtnHeld and FBtnHeldInside then
    Result := [tysActive]
  else if FBtnHot and not FBtnHeld then
    Result := [tysHover]
  else
    Result := [tysNormal];
end;

procedure TTyCustomEditButton.PaintTrailing(APainter: TTyPainter; const AZone: TRect;
  const AStyle: TTyStyleSet);
begin
  PaintButton(APainter, AZone, AStyle);
end;

procedure TTyCustomEditButton.PaintLeading(APainter: TTyPainter; const AZone: TRect;
  const AStyle: TTyStyleSet);
begin
  PaintButton(APainter, AZone, AStyle);
end;

procedure TTyCustomEditButton.PaintButton(APainter: TTyPainter; const AZone: TRect;
  const AStyle: TTyStyleSet);
var
  w, bw, padT, padB: Integer;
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
  w := ButtonWidthPx(APainter.PPI);
  if (w <= 0) or (AZone.Right <= AZone.Left) then Exit;
  padT := APainter.Scale(AStyle.Padding.Top);
  padB := APainter.Scale(AStyle.Padding.Bottom);
  bw := TyFieldFrameInsetPx(APainter, AStyle);
  { The zone the painter was given is the button plus Spacing, a padding short of the top and
    bottom: the button is its outer end, grown back to the field's full height (ButtonRect).
    The fill stays inside the frame, border and focus ring both, and is rounded only at the
    field's own corners on the button's side. }
  if FLayout = taRightJustify then
  begin
    col := Rect(AZone.Left, AZone.Top - padT, AZone.Left + w, AZone.Bottom + padB);
    inner := Rect(AZone.Left + bw, col.Top + bw, col.Right + 1, col.Bottom - bw);
  end
  else
  begin
    col := Rect(AZone.Right - w, AZone.Top - padT, AZone.Right, AZone.Bottom + padB);
    inner := Rect(col.Left - 1, col.Top + bw, AZone.Right - bw, col.Bottom - bw);
  end;
  st := ButtonStates;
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
  { Not flat: the face is also parted from the text by a hairline in the field's border colour
    -- in a theme whose button face is the field's own white it is what makes the button a
    button. A 3D well (classic) has no such colour; there the grey face does it, and a bevelled
    button needs none. }
  if (not FFlat) and not bevel then
  begin
    frame := TyFrameStyle(AStyle, corners);
    if TyBorderVisible(frame) and (frame.BorderStyle = tbsSolid) then
    begin
      line := APainter.Scale(1);
      if line < 1 then line := 1;
      if FLayout = taRightJustify then
        divider := Rect(col.Right - line, inner.Top, col.Right, inner.Bottom)
      else
        divider := Rect(col.Left, inner.Top, col.Left + line, inner.Bottom);
      lineFill := Default(TTyFill);
      lineFill.Kind := tfkSolid;
      lineFill.Color := frame.BorderColor;
      APainter.FillBackground(divider, lineFill, 0);
    end;
  end;
  { The content between the field's paddings, over the whole column (a chevron sits exactly
    where TTyComboEdit always drew it). }
  content := Rect(col.Left, AZone.Top, col.Right, AZone.Bottom);
  PaintButtonContent(APainter, content, AStyle, ink);
end;

procedure TTyCustomEditButton.PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
var
  idx, side, sz, i: Integer;
  bmp: TBGRABitmap;
  d, gap, cx, cy: Double;
begin
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  idx := FImageRef.DrawnIndex;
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
    bmp := TyRenderImageScaled(APainter, FImageRef.Images, idx, sz, not ButtonUsable, AInk);
    if bmp <> nil then
    try
      APainter.DrawGlyphBitmap(ARect, bmp);
    finally
      bmp.Free;
    end;
    Exit;
  end;
  if FButtonCaption <> '' then
  begin
    APainter.DrawText(ARect, FButtonCaption, AStyle.FontName, ResolveFontSize(AStyle),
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

end.
