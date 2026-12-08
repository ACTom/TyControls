unit tyControls.ComboEdit;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, LCLType,
  tyControls.Types, tyControls.Painter, tyControls.StyleModel, tyControls.Edit,
  tyControls.Base, tyControls.Controller, tyControls.EditButton;

type
  { An edit with a trailing drop-down button. Clicking the button (or calling DropDown)
    fires OnDropDown, where the caller shows an arbitrary popup (colour grid, calculator,
    date picker, …) and writes the chosen value back into Text. The base for the richer
    combo-style edits.

    #334: an edit button (TTyCustomEditButton) whose button is a drop chevron: the drop zone's
    width (TyDropZoneWidth, as before), fired on the PRESS as a drop-down opens, flat at rest
    as it always was, and lit under the pointer and while pressed like the spin buttons.
    ReadOnly turns it off (#159). What TTyComboEdit publishes is unchanged. }
  TTyCustomComboEdit = class(TTyCustomEditButton)
  private
    FOnDropDown: TNotifyEvent;
  protected
    { Read the drop-button width live (like TTyComboBox.ButtonWidthLogical), so the trailing
      chevron zone tracks the theme's density and lines up with a combo box's. }
    function ThemeButtonWidth: Integer; override;
    { True: the drop zone holds its own room around the arrow, so it is the field's inset on
      the side Layout gives it, and the text runs to it -- plus Spacing, without the padding
      (#369). A plain edit button's button keeps the padding beside it, and so does the side
      with a second button (#434). }
    function RightReserveIsInset: Boolean; override;
    function LeftReserveIsInset: Boolean; override;
    function ButtonClicksOnPress: Boolean; override;
    procedure PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor); override;
    { The button's click is the drop-down. }
    procedure ButtonClick; override;
  public
    constructor Create(AOwner: TComponent); override;
    // Fire OnDropDown (also triggered by clicking the trailing button).
    procedure DropDown;
  protected
    property OnDropDown: TNotifyEvent read FOnDropDown write FOnDropDown;
    { The chevron at rest on the field's ground, as it always was: the constructor's value, so
      a descendant that publishes Flat writes only a change. }
    property Flat default True;
  end;

  { TTyComboEdit publishes TTyCustomComboEdit's properties; everything lives in TTyCustomComboEdit. }
  TTyComboEdit = class(TTyCustomComboEdit)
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
    property OnDropDown;
  end;

implementation

constructor TTyCustomComboEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Flat := True;   // the chevron at rest on the field's ground, as it always was
end;

function TTyCustomComboEdit.ThemeButtonWidth: Integer;
begin
  Result := TyDropZoneWidth(ActiveController);
end;

function TTyCustomComboEdit.RightReserveIsInset: Boolean;
begin
  { The zone is TyDropZoneWidth: the button column and --field-drop-pad either side of the V,
    the arrow 10 px from the border in the default theme. The text ends where it begins, as in
    a TTyComboBox, not one right padding before it as well (#369). Only where the chevron is
    the button next to the text: a second button there (#434) is a plain button, with the
    padding beside it. }
  Result := (Layout <> taRightJustify) and not SideHasSecondButton(True);
end;

function TTyCustomComboEdit.LeftReserveIsInset: Boolean;
begin
  { The same zone, when Layout puts it on the left (#369). }
  Result := (Layout = taRightJustify) and not SideHasSecondButton(False);
end;

function TTyCustomComboEdit.ButtonClicksOnPress: Boolean;
begin
  Result := True;
end;

procedure TTyCustomComboEdit.PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
begin
  TyDrawDropChevron(APainter, ActiveController, ARect, AInk);   // like TTyComboBox
end;

procedure TTyCustomComboEdit.ButtonClick;
begin
  inherited ButtonClick;
  DropDown;
end;

procedure TTyCustomComboEdit.DropDown;
begin
  if Assigned(FOnDropDown) then FOnDropDown(Self);
end;

end.
