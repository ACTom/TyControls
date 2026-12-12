unit tyControls.ColorToolButton;
{$mode objfpc}{$H+}

{ TTyColorToolButton (#298): the tool button of a text colour, a highlight or a fill. A click
  applies the colour it shows in the bar under its glyph (SelectedColor); the arrow drops its
  own colour card (Palette, a TTyColorPalette) under it; a pick in the card becomes
  SelectedColor and is applied at once.

  Applying is one routine (ApplyColor): the button's Action gets SelectedColor first when it
  has a published Color property (the rich edit's colour actions have one), then OnApplyColor,
  then the ordinary click (OnClick, or the action runs). A button bound to such an action needs
  no code.

  Built from three parts that stand alone: the colour bar of a glyph button (ShowColorBar,
  ColorBarColor), a tool button's DropdownPopover and the colour palette. The palette is a
  sub-component of the button: the Object Inspector shows its properties under the button and
  the form file stores them there. While the card is closed the palette has no parent; the
  card (a popover owned by the button) parents it into its window when it drops and gives it
  back when it closes. }

interface

uses
  Classes, SysUtils, Controls, Graphics, LCLType, TypInfo,
  tyControls.Types, tyControls.Base, tyControls.GlyphButtons, tyControls.ToolBar,
  tyControls.Popover, tyControls.ColorPalette;

type
  TTyCustomColorToolButton = class(TTyCustomToolButton)
  private
    FSelectedColor: TColor;
    FPalette: TTyColorPalette;
    { True while the button writes its colour into the palette: the palette's OnChange is
      then the button's own echo, not a change to follow. }
    FSyncing: Boolean;
    { True while a key press is being handled: a card dropped from the keyboard takes the
      focus, one dropped by the mouse leaves it where the click put it. }
    FKeyDrop: Boolean;
    FOnApplyColor: TTyColorPickedEvent;
    FOnChange: TNotifyEvent;
    procedure SetSelectedColor(AValue: TColor);
    function GetStyle: TTyToolButtonStyle;
    procedure SetStyle(AValue: TTyToolButtonStyle);
    function GetCard: TTyCustomPopover;
    { The palette's SelectedColor changed (from code, or a pick): follow it. }
    procedure PaletteChanged;
    { A colour was picked in the card: it is SelectedColor now, the card closes, it applies. }
    procedure PalettePicked(AColor: TColor);
    { Write SelectedColor into the action's published Color, when it has one of an integer
      type. RTTI, so no unit that declares such an action is needed here. }
    procedure WriteActionColor;
    { Ready the card for a drop: the side it lines up with (the popover does not mirror its
      placement for right to left, so the button asks for the other edge), the palette's
      direction and size, the button's style controller. }
    procedure PrepareCard;
  protected
    { The card: a popover holding Palette, dropped under the button with no arrow. Virtual so
      a descendant (or a test) can drop some other popover class. Called once, in Create. }
    function CreateCard: TTyCustomPopover; virtual;
    { Readies the card (PrepareCard), then drops it as every tool button drops its
      DropdownPopover; a card dropped from the keyboard takes the focus. }
    procedure ShowDropdownPopover; override;
    { A click on the main area applies (ApplyColor). A click on a tbsButtonDrop only drops the
      card: a pick in it applies. }
    procedure PrimaryClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Fires OnApplyColor with SelectedColor. }
    procedure DoApplyColor; virtual;
    { Fires OnChange. }
    procedure DoChange; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Apply SelectedColor as a click on the button does: the action's Color (see the unit's
      comment), OnApplyColor, then OnClick or the action. Nothing while disabled. }
    procedure ApplyColor;
    { Drop the card under the button, as a click on the arrow does. }
    procedure DropDown;
    { Close the card. }
    procedure CloseUp;
    { The card is up. }
    function DroppedDown: Boolean;
    { The colour a click applies and the bar shows. clDefault is "automatic" (the bar in the
      text colour, the card's Automatic row marked), clNone is "no colour" (an empty outlined
      bar, the No Color row marked); both reach OnApplyColor and the action as they are.
      Writing it marks the card and repaints the bar; OnChange fires when it changes. It does
      not write the action's Color: only applying does. }
    property SelectedColor: TColor read FSelectedColor write SetSelectedColor default clDefault;
    { The card's settings: which sections, which colours, the captions. A sub-component: edited
      under the button in the Object Inspector and stored there in the form file; a palette
      nobody changed stores nothing. Its SelectedColor follows the button's and is not stored;
      its position, size and tab order are the card's business and are not stored either. }
    property Palette: TTyColorPalette read FPalette;
    { tbsDropDown (a click applies, the arrow drops the card) or tbsButtonDrop (any click
      drops the card, a pick applies). Any other style is taken as tbsDropDown. }
    property Style: TTyToolButtonStyle read GetStyle write SetStyle default tbsDropDown;
    property ShowColorBar default True;
    { A colour was applied: a click on the button, or a pick in the card. AColor is
      SelectedColor. Fired after the action's Color was written and before OnClick / the
      action runs. }
    property OnApplyColor: TTyColorPickedEvent read FOnApplyColor write FOnApplyColor;
    { SelectedColor changed. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { TTyColorToolButton publishes TTyCustomColorToolButton's properties; everything lives in
    TTyCustomColorToolButton. }
  TTyColorToolButton = class(TTyCustomColorToolButton)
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
    property ChildSizing;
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
    property AnimationsEnabled;
    property Alignment;
    property ShowAccelChar;
    property ShowBadge;
    property BadgeValue;
    property BadgePosition;
    property OnBadgeDisplay;
    property Caption;
    property Align;
    property Anchors;
    property IconFont;
    property GlyphName;
    property GlyphKind;
    property GlyphSize;
    property GlyphColor;
    property Images;
    property ImageName;
    property GlyphLayout;
    property Spacing;
    property ShowCaption;
    property Style;
    property Wrap;
    property ImageIndex;
    property ShowColorBar;
    property SelectedColor;
    property Palette;
    property OnApplyColor;
    property OnChange;
    property Marked;
    property Indeterminate;
  end;

implementation

uses
  Forms;   // Screen: the PPI the popover places its window at

type
  { The palette a colour tool button holds: a TTyColorPalette that tells its button of a
    change and a pick, closes the card before More Colors opens its dialog, and keeps out of
    the form file what is the card's business (where it sits, its size while it sizes itself,
    its tab order) and what is the button's (the colour it marks). }
  TTyColorToolButtonPalette = class(TTyColorPalette)
  private
    FButton: TTyCustomColorToolButton;
    function IsSizeStored: Boolean;
  protected
    procedure DoChange; override;
    procedure DoColorPicked(AColor: TColor); override;
    procedure ActivateEntry(AIndex: Integer); override;
  public
    { Paint at APPI from now on, and -- while it sizes itself -- take the size it needs there.
      The palette is no control of the form, so the form's scaling never reaches it; the card
      measures it before it is put in the card's window, where it then paints. }
    procedure FitTo(APPI: Integer);
  published
    property Left stored False;
    property Top stored False;
    property Width stored IsSizeStored;
    property Height stored IsSizeStored;
    property TabOrder stored False;
    property SelectedColor stored False;
  end;

{ TTyColorToolButtonPalette }

function TTyColorToolButtonPalette.IsSizeStored: Boolean;
begin
  Result := not AutoSize;
end;

procedure TTyColorToolButtonPalette.FitTo(APPI: Integer);
var
  w, h: Integer;
  e: TTyColorPaletteEntries;
  l: TTyColorPaletteLabels;
  s: TTyColorPaletteStrips;
begin
  if APPI <= 0 then APPI := 96;
  if Font.PixelsPerInch <> APPI then Font.PixelsPerInch := APPI;
  if not AutoSize then Exit;
  w := NaturalWidth(APPI);
  BuildLayout(APPI, w, False, e, l, s, h);
  InvalidatePreferredSize;
  if (w > 0) and (h > 0) then SetBounds(Left, Top, w, h);
end;

procedure TTyColorToolButtonPalette.DoChange;
begin
  inherited DoChange;
  if FButton <> nil then FButton.PaletteChanged;
end;

procedure TTyColorToolButtonPalette.DoColorPicked(AColor: TColor);
begin
  inherited DoColorPicked(AColor);
  if FButton <> nil then FButton.PalettePicked(AColor);
end;

procedure TTyColorToolButtonPalette.ActivateEntry(AIndex: Integer);
begin
  { More Colors opens a dialog: the card goes first, or it would stay up behind it (and the
    dialog taking the activation would dismiss it as a click outside anyway). }
  if (FButton <> nil) and (AIndex >= 0) and (AIndex < EntryCount)
     and (EntryKind(AIndex) = cpsMoreColors) then
    FButton.CloseUp;
  inherited ActivateEntry(AIndex);
end;

{ TTyCustomColorToolButton }

constructor TTyCustomColorToolButton.Create(AOwner: TComponent);
const
  { The icon a colour button is made for, logical px: the tool bars' usual 16. }
  CDefaultIconSize = 16;
var
  card: TTyCustomPopover;
  S: TTyStyleSet;
begin
  inherited Create(AOwner);
  TTyCustomToolButton(Self).Style := tbsDropDown;
  { #299. What a colour button dropped on a form needs, computed from the theme: the main part
    -- its padding on both sides round an icon of the tool bars' usual size -- and the arrow
    part beside it (SplitParts' rule: padding + content + padding + the arrow part). A tool bar
    sizes it anyway. }
  S := CurrentStyle;
  Width := S.Padding.Left + CDefaultIconSize + S.Padding.Right + ArrowZoneWidth(96);
  ShowColorBar := True;
  FSelectedColor := clDefault;
  ColorBarColor := clDefault;
  FPalette := TTyColorToolButtonPalette.Create(Self);
  TTyColorToolButtonPalette(FPalette).FButton := Self;
  FPalette.SetSubComponent(True);
  FPalette.SelectedColor := clDefault;
  card := CreateCard;
  card.Placement := ppBottomLeft;
  card.ShowArrow := False;
  { The palette draws a frame of its own (TyColorPalette, a TyPanel): it is the card's frame,
    and the popover adds neither padding nor a second border round it. }
  card.StyleOverride := 'padding: 0; border-width: 0;';
  card.Content := FPalette;
  DropdownPopover := card;
end;

function TTyCustomColorToolButton.CreateCard: TTyCustomPopover;
begin
  Result := TTyPopover.Create(Self);
end;

function TTyCustomColorToolButton.GetCard: TTyCustomPopover;
begin
  Result := DropdownPopover;
end;

function TTyCustomColorToolButton.GetStyle: TTyToolButtonStyle;
begin
  Result := TTyCustomToolButton(Self).Style;
end;

procedure TTyCustomColorToolButton.SetStyle(AValue: TTyToolButtonStyle);
begin
  if not (AValue in [tbsDropDown, tbsButtonDrop]) then AValue := tbsDropDown;
  TTyCustomToolButton(Self).Style := AValue;
end;

procedure TTyCustomColorToolButton.SetSelectedColor(AValue: TColor);
begin
  if FSelectedColor = AValue then Exit;
  FSelectedColor := AValue;
  ColorBarColor := AValue;
  FSyncing := True;
  try
    FPalette.SelectedColor := AValue;
  finally
    FSyncing := False;
  end;
  if not (csLoading in ComponentState) then DoChange;
end;

procedure TTyCustomColorToolButton.PaletteChanged;
begin
  if FSyncing then Exit;
  SelectedColor := FPalette.SelectedColor;
end;

procedure TTyCustomColorToolButton.PalettePicked(AColor: TColor);
begin
  SelectedColor := AColor;
  CloseUp;
  ApplyColor;
end;

procedure TTyCustomColorToolButton.DoChange;
begin
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyCustomColorToolButton.DoApplyColor;
begin
  if Assigned(FOnApplyColor) then FOnApplyColor(Self, FSelectedColor);
end;

procedure TTyCustomColorToolButton.WriteActionColor;
var
  pi: PPropInfo;
begin
  if Action = nil then Exit;
  pi := GetPropInfo(Action, 'Color');
  if (pi = nil) or (pi^.SetProc = nil) then Exit;
  if not (pi^.PropType^.Kind in [tkInteger, tkInt64]) then Exit;
  SetOrdProp(Action, pi, FSelectedColor);
end;

procedure TTyCustomColorToolButton.ApplyColor;
begin
  if not IsEnabled then Exit;
  WriteActionColor;
  DoApplyColor;
  inherited PrimaryClick;   // the ordinary click: OnClick, or the action runs
end;

procedure TTyCustomColorToolButton.PrimaryClick;
begin
  if Style = tbsButtonDrop then Exit;   // that click dropped the card; a pick applies
  ApplyColor;
end;

procedure TTyCustomColorToolButton.PrepareCard;
var
  card: TTyCustomPopover;
begin
  card := GetCard;
  if card = nil then Exit;
  if IsRightToLeft then
    card.Placement := ppBottomRight
  else
    card.Placement := ppBottomLeft;
  card.Controller := ActiveController;
  FPalette.BiDiMode := BiDiMode;
  { The popover measures its content as it stands, and places its window at the screen's PPI
    (ShowAt): the palette is sized there before it goes in. }
  TTyColorToolButtonPalette(FPalette).FitTo(Screen.PixelsPerInch);
end;

procedure TTyCustomColorToolButton.ShowDropdownPopover;
begin
  PrepareCard;
  inherited ShowDropdownPopover;
  if FKeyDrop and DroppedDown and FPalette.CanFocus then FPalette.SetFocus;
end;

procedure TTyCustomColorToolButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  FKeyDrop := True;
  try
    inherited KeyDown(Key, Shift);
  finally
    FKeyDrop := False;
  end;
end;

procedure TTyCustomColorToolButton.DropDown;
begin
  if not DroppedDown then ShowDropdownPopover;
end;

procedure TTyCustomColorToolButton.CloseUp;
begin
  if GetCard <> nil then GetCard.Hide;
end;

function TTyCustomColorToolButton.DroppedDown: Boolean;
begin
  Result := (GetCard <> nil) and GetCard.Showing;
end;

end.
