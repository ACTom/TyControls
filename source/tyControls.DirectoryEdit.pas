unit tyControls.DirectoryEdit;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Dialogs, LCLType, LazFileUtils,
  EditBtn,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Edit,
  tyControls.EditButton, tyControls.Dialogs.SelectPath;

type
  { LCL's own event type, from EditBtn (as TTyFileNameEdit's). }
  TAcceptFileNameEvent = EditBtn.TAcceptFileNameEvent;

  { #336. An edit whose button opens a folder picker and writes the chosen folder back -- LCL's
    TDirectoryEdit (editbtn.pas), on TTyCustomEditButton (#334). The published properties carry
    LCL's names, defaults and meaning; the picker is TyControls' own TTySelectPathDialog.

    Directory is the text. The picker starts at Directory when that folder exists, else at
    RootDir. ShowHidden lists hidden folders in it -- LCL publishes the property and never
    reads it; here it does what it says. As LCL's, RunDialog runs CreateDialog, ExecuteDialog
    and GetDialogResult, each virtual, so a descendant plugs in another picker or another way
    of running it. OnAcceptDirectory sees the chosen folder first and may change it, or veto it
    with ''. The button shows a folder icon unless it is given an image or a caption. }
  TTyCustomDirectoryEdit = class(TTyCustomEditButton)
  private
    FDialogTitle: string;
    FRootDir: string;
    FOnAcceptDir: TAcceptFileNameEvent;
    FShowHidden: Boolean;
    FDialogOptions: TOpenOptions;
    function GetDirectory: string;
    procedure SetDirectory(const AValue: string);
  protected
    { The picker, set up from the properties: starting at Directory (or RootDir), DialogTitle,
      DialogOptions, ShowHidden. The caller frees it. }
    function CreateDialog: TTySelectPathDialog; virtual;
    { Shows ADialog; True when the user chose. ADialog.Execute here; the seam a test or a
      descendant that answers without a window overrides. }
    function ExecuteDialog(ADialog: TTySelectPathDialog): Boolean; virtual;
    { The folder ADialog answered. }
    function GetDialogResult(ADialog: TTySelectPathDialog): string; virtual;
    { The button's click: OnButtonClick, then the picker. }
    procedure ButtonClick; override;
    { The folder icon, unless an image or a caption is set. }
    procedure PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor); override;
    { The folder icon is content: the button is as wide as it with the field's padding. }
    function ButtonContentWidth(APPI: Integer): Integer; override;

    { The text, as LCL's (which also writes both to the form file). }
    property Directory: string read GetDirectory write SetDirectory;
    { Where the picker starts when Directory is not an existing folder. }
    property RootDir: string read FRootDir write FRootDir;
    property OnAcceptDirectory: TAcceptFileNameEvent read FOnAcceptDir write FOnAcceptDir;
    property DialogTitle: string read FDialogTitle write FDialogTitle;
    property DialogOptions: TOpenOptions read FDialogOptions write FDialogOptions
      default DefaultOpenDialogOptions;
    { Hidden folders are listed in the picker (also with ofForceShowHidden in DialogOptions). }
    property ShowHidden: Boolean read FShowHidden write FShowHidden default False;
  public
    constructor Create(AOwner: TComponent); override;
    { Runs the picker the button runs. Public and virtual, as LCL's. }
    procedure RunDialog; virtual;
  end;

  { TTyDirectoryEdit publishes TTyCustomDirectoryEdit's properties; everything lives in TTyCustomDirectoryEdit. }
  TTyDirectoryEdit = class(TTyCustomDirectoryEdit)
  published
    property Directory;
    property RootDir;
    property OnAcceptDirectory;
    property DialogTitle;
    property DialogOptions;
    property ShowHidden;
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
    property HideSelection;
    property AutoSelect;
    property TextHint;
    property Alignment;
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

implementation

{ TTyCustomDirectoryEdit }

constructor TTyCustomDirectoryEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDialogOptions := DefaultOpenDialogOptions;
  FShowHidden := False;
end;

function TTyCustomDirectoryEdit.GetDirectory: string;
begin
  Result := Text;
end;

procedure TTyCustomDirectoryEdit.SetDirectory(const AValue: string);
begin
  if Text <> AValue then Text := AValue;
end;

function TTyCustomDirectoryEdit.CreateDialog: TTySelectPathDialog;
begin
  Result := TTySelectPathDialog.Create(Self);
  { As LCL: an existing Directory is where the picker opens; otherwise RootDir is. Root (which
    would shut the picker inside one folder) is left alone: LCL's RootDir only says where to
    start. }
  if (Directory <> '') and DirectoryExistsUTF8(Directory) then
    Result.Directory := Directory
  else
    Result.Directory := FRootDir;
  Result.Options := FDialogOptions;
  Result.Caption := FDialogTitle;
  Result.ShowHidden := FShowHidden or (ofForceShowHidden in FDialogOptions);
end;

function TTyCustomDirectoryEdit.ExecuteDialog(ADialog: TTySelectPathDialog): Boolean;
begin
  Result := ADialog.Execute;
end;

function TTyCustomDirectoryEdit.GetDialogResult(ADialog: TTySelectPathDialog): string;
begin
  Result := ADialog.Directory;
end;

procedure TTyCustomDirectoryEdit.RunDialog;
var
  d: TTySelectPathDialog;
  dir: string;
  ok: Boolean;
begin
  dir := '';
  d := CreateDialog;
  try
    ok := ExecuteDialog(d);
    if ok then dir := GetDialogResult(d);
  finally
    d.Free;
  end;
  if not ok then Exit;
  { LCL's order: the dialog is gone before OnAcceptDirectory runs, and '' refuses the choice. }
  if Assigned(FOnAcceptDir) then FOnAcceptDir(Self, dir);
  if dir <> '' then Directory := dir;
end;

procedure TTyCustomDirectoryEdit.ButtonClick;
begin
  inherited ButtonClick;   // OnButtonClick
  RunDialog;               // then FocusOnButtonClick, after the picker (ClickButton), as LCL
end;

function TTyCustomDirectoryEdit.ButtonContentWidth(APPI: Integer): Integer;
begin
  if HasOwnButtonContent then
    Result := inherited ButtonContentWidth(APPI)
  else
    Result := MulDiv(TyEditButtonIconSize, APPI, 96);
end;

procedure TTyCustomDirectoryEdit.PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
begin
  if HasOwnButtonContent then
    inherited PaintButtonContent(APainter, ARect, AStyle, AInk)
  else
    TyDrawEditButtonIcon(APainter, ARect, ebiFolder, AInk);
end;

end.
