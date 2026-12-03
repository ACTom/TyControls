unit tyControls.LabeledEdit;
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Controls, ExtCtrls, LCLType, LMessages,
  tyControls.Controller, tyControls.Edit, tyControls.TyLabel;

const
  TyLabeledEditDefaultSpacing = 3;   // TLabeledEdit.LabelSpacing at 96 PPI

type
  { Owned by the edit, parented beside it. Only the label's own settings
    belong in the form file. The edit supplies its anchors and focus target. }
  TTyBoundLabel = class(TTyCustomLabel)
  private
    FFitClass, FFitOverride: string;
    function IsFixedSize: Boolean;
    function StoreWidth: Boolean;
    procedure Refit;
  protected
    procedure DoUpdateSizeConstraints; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
      const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer); override;
    property FocusControl;
  published
    property AnchorSideLeft stored False;
    property AnchorSideTop stored False;
    property AnchorSideRight stored False;
    property AnchorSideBottom stored False;
    property Left stored False;
    property Top stored False;
    property AutoSize default True;
    property Width stored StoreWidth;
    property Height stored IsFixedSize;
    property Caption;
    property Alignment;
    property Layout;
    property WordWrap;
    property Transparent;
    property Font;
    property ParentFont;
    property ShowHint;
    property ParentShowHint;
    property PopupMenu;
    property StyleClass;
    property StyleOverride;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    property DragCursor;
    property DragMode;
    property OnDragDrop;
    property OnDragOver;
    property OnStartDrag;
    property OnEndDrag;
  end;

  TTyCustomLabeledEdit = class(TTyCustomEdit)
  private
    FEditLabel: TTyBoundLabel;
    FLabelPosition: TLabelPosition;
    FLabelSpacing: Integer;
    procedure SetLabelPosition(AValue: TLabelPosition);
    procedure SetLabelSpacing(AValue: Integer);
    procedure AnchorLabel(APPI: Integer);
  protected
    procedure SetName(const Value: TComponentName); override;
    procedure SetParent(AParent: TWinControl); override;
    procedure SetController(AValue: TTyCustomStyleController); override;
    procedure VisibleChanged; override;
    procedure EnabledChanged; override;
    procedure CMBiDiModeChanged(var Msg: TLMessage); message CM_BIDIMODECHANGED;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    property EditLabel: TTyBoundLabel read FEditLabel;
    property LabelPosition: TLabelPosition read FLabelPosition write SetLabelPosition default lpAbove;
    property LabelSpacing: Integer read FLabelSpacing write SetLabelSpacing
      default TyLabeledEditDefaultSpacing;
  end;

  TTyLabeledEdit = class(TTyCustomLabeledEdit)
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
    property EditLabel;
    property LabelPosition;
    property LabelSpacing;
    property BiDiMode;
    property ParentBiDiMode;
  end;

implementation

constructor TTyBoundLabel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  SetSubComponent(True);
  ControlStyle := ControlStyle + [csNoDesignSelectable] - [csSetCaption];
  Name := 'SubLabel';
  FFitsToStyle := True;
  AutoSize := True;
end;

function TTyBoundLabel.IsFixedSize: Boolean;
begin
  Result := not AutoSize;
end;

function TTyBoundLabel.StoreWidth: Boolean;
begin
  Result := not AutoSize or WordWrap;
end;

procedure TTyBoundLabel.Refit;
begin
  if not AutoSize or ([csLoading, csDestroying] * ComponentState <> []) then Exit;
  InvalidatePreferredSize;
  AdjustSize;
end;

procedure TTyBoundLabel.DoUpdateSizeConstraints;
begin
  inherited DoUpdateSizeConstraints;
  { Local changes leave the model's theme version unchanged. }
  if (FFitClass = StyleClass) and (FFitOverride = StyleOverride) then Exit;
  FFitClass := StyleClass;
  FFitOverride := StyleOverride;
  Refit;
end;

procedure TTyBoundLabel.AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
  const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer);
begin
  inherited AutoAdjustLayout(AMode, AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth);
  { LCL scales this sibling's BorderSpacing in its own pass. Recompute the
    gap here from logical pixels to avoid rounding drift between monitors. }
  if (AMode in [lapAutoAdjustForDPI, lapAutoAdjustWithoutHorizontalScrolling])
     and (AToPPI > 0) and (Owner is TTyCustomLabeledEdit) then
    TTyCustomLabeledEdit(Owner).AnchorLabel(AToPPI);
end;

constructor TTyCustomLabeledEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLabelPosition := lpAbove;
  FLabelSpacing := TyLabeledEditDefaultSpacing;
  FEditLabel := TTyBoundLabel.Create(Self);
  FEditLabel.FocusControl := Self;
end;

procedure TTyCustomLabeledEdit.AnchorLabel(APPI: Integer);
const
  Side: array[TLabelPosition] of TAnchorKind = (akBottom, akTop, akRight, akLeft);
begin
  if (FEditLabel = nil) or (Parent = nil) then Exit;
  FEditLabel.AnchorToCompanion(Side[FLabelPosition], MulDiv(FLabelSpacing, APPI, 96), Self);
end;

procedure TTyCustomLabeledEdit.SetLabelPosition(AValue: TLabelPosition);
begin
  if FLabelPosition = AValue then Exit;
  FLabelPosition := AValue;
  AnchorLabel(Font.PixelsPerInch);
end;

procedure TTyCustomLabeledEdit.SetLabelSpacing(AValue: Integer);
begin
  if FLabelSpacing = AValue then Exit;
  FLabelSpacing := AValue;
  AnchorLabel(Font.PixelsPerInch);
end;

procedure TTyCustomLabeledEdit.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  if FEditLabel = nil then Exit;
  FEditLabel.Parent := Parent;
  AnchorLabel(Font.PixelsPerInch);
end;

procedure TTyCustomLabeledEdit.Loaded;
begin
  inherited Loaded;
  AnchorLabel(Font.PixelsPerInch);
end;

procedure TTyCustomLabeledEdit.SetName(const Value: TComponentName);
var
  UsesName: Boolean;
begin
  UsesName := (csDesigning in ComponentState) and (FEditLabel <> nil)
    and ((FEditLabel.Caption = '') or SameText(FEditLabel.Caption, Name));
  inherited SetName(Value);
  if UsesName then FEditLabel.Caption := Name;
end;

procedure TTyCustomLabeledEdit.SetController(AValue: TTyCustomStyleController);
begin
  inherited SetController(AValue);
  if (FEditLabel = nil) or (FEditLabel.Controller = Controller) then Exit;
  FEditLabel.Controller := Controller;
  FEditLabel.Refit;   // two controllers can have the same theme version
end;

procedure TTyCustomLabeledEdit.VisibleChanged;
begin
  inherited VisibleChanged;
  if FEditLabel <> nil then FEditLabel.Visible := Visible;
end;

procedure TTyCustomLabeledEdit.EnabledChanged;
begin
  inherited EnabledChanged;
  if FEditLabel <> nil then FEditLabel.Enabled := Enabled;
end;

procedure TTyCustomLabeledEdit.CMBiDiModeChanged(var Msg: TLMessage);
begin
  inherited CMBiDiModeChanged(Msg);
  if FEditLabel <> nil then FEditLabel.BiDiMode := BiDiMode;
end;

procedure TTyCustomLabeledEdit.Notification(AComponent: TComponent; Operation: TOperation);
var
  ControllerRemoved: Boolean;
begin
  ControllerRemoved := (Operation = opRemove) and (AComponent = Controller);
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FEditLabel) then FEditLabel := nil;
  { Inherited notified the owned label and cleared both controller references.
    The removed controller's model may already be gone. }
  if ControllerRemoved and not (csDestroying in ComponentState) then
  begin
    TyDefaultController.RegisterStyleable(Self);
    Invalidate;
    if (FEditLabel <> nil) and (FEditLabel.Controller = nil) then
    begin
      TyDefaultController.RegisterStyleable(FEditLabel);
      FEditLabel.Invalidate;
      FEditLabel.Refit;
    end;
  end;
end;

end.
