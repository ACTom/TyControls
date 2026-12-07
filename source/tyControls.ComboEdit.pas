unit tyControls.ComboEdit;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, LCLType,
  tyControls.Types, tyControls.Painter, tyControls.StyleModel, tyControls.Edit,
  tyControls.Base, tyControls.Controller;

type
  { An edit with a trailing drop-down button. Clicking the button (or calling DropDown)
    fires OnDropDown, where the caller shows an arbitrary popup (colour grid, calculator,
    date picker, …) and writes the chosen value back into Text. The base for the richer
    combo-style edits. Reuses the TTyEdit text engine + 'TyEdit' theme via the
    RightReserve/PaintTrailing hooks. }
  TTyComboEdit = class(TTyEdit)
  private
    FOnDropDown: TNotifyEvent;
  protected
    function RightReserve(APPI: Integer): Integer; override;
    { True: the drop zone holds its own room around the arrow, so the text runs to it (#369). }
    function RightReserveIsInset: Boolean; override;
    procedure PaintTrailing(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    // Fire OnDropDown (also triggered by clicking the trailing button).
    procedure DropDown;
  published
    property OnDropDown: TNotifyEvent read FOnDropDown write FOnDropDown;
  end;

implementation

constructor TTyComboEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
end;

function TTyComboEdit.RightReserve(APPI: Integer): Integer;
begin
  { Read the drop-button width live (like TTyComboBox.ButtonWidthLogical), so the
    trailing chevron zone tracks the theme's density and lines up with a combo box's.
    No constructor cache. }
  Result := MulDiv(TyDropZoneWidth(ActiveController), APPI, 96);
end;

function TTyComboEdit.RightReserveIsInset: Boolean;
begin
  { The zone is TyDropZoneWidth: the button column and --field-drop-pad either side of the V,
    the arrow 10 px from the border in the default theme. The text ends where it begins, as in
    a TTyComboBox, not one right padding before it as well (#369). }
  Result := True;
end;

procedure TTyComboEdit.PaintTrailing(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet);
begin
  TyDrawDropChevron(APainter, ActiveController, AZone, AStyle.TextColor);   // like TTyComboBox
end;

procedure TTyComboEdit.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbLeft) and PtInRect(TrailingZone(Font.PixelsPerInch), Point(X, Y)) then
  begin
    if not ReadOnly then DropDown;   // #159: read-only, the button is off, as LCL's TEditButton
    Exit;   // consumed by the button
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TTyComboEdit.DropDown;
begin
  if Assigned(FOnDropDown) then FOnDropDown(Self);
end;

end.
