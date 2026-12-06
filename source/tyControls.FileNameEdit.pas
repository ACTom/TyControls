unit tyControls.FileNameEdit;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Dialogs, LCLType, LazFileUtils,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Edit,
  tyControls.EditButton, tyControls.Dialogs.FileDialog;

type
  { Which dialog the button opens. LCL's TDialogKind with LCL's identifiers in LCL's order, so a
    form converted from TFileNameEdit loads (DialogKind = dkSave streams by name). Our own type,
    not EditBtn's: that unit brings LCL's calendar, calculator and time pop-ups into every
    program. A unit that uses EditBtn as well may have to qualify the names
    (tyControls.FileNameEdit.dkSave). }
  TTyDialogKind = (dkOpen, dkSave, dkPictureOpen, dkPictureSave);

  { #335. An edit whose button opens a file dialog and writes the chosen file back -- LCL's
    TFileNameEdit (editbtn.pas), on TTyCustomEditButton (#334). The published properties carry
    LCL's names, defaults and meaning; the dialogs are TyControls' own (TTyOpenDialog,
    TTySaveDialog and their picture variants), so the picker matches the rest of the
    application.

    FileName is the text: writing one shows it (only its name under HideDirectories), and what
    the user types is the file name. The button, like LCL's, runs RunDialog: CreateDialog makes
    the dialog for DialogKind, ExecuteDialog shows it, SaveDialogResult takes the answer --
    each virtual, so a descendant plugs in another dialog or another way of running it.
    OnAcceptFileName sees the chosen name first and may change it, or veto it with ''.
    OnFolderChange fires while the dialog moves between folders. The button shows a file icon
    unless it is given an image or a caption of its own. }
  TTyCustomFileNameEdit = class(TTyCustomEditButton)
  private
    FDialogOptions: TOpenOptions;
    FFileName: string;
    FDialogFiles: TStrings;
    FDialogKind: TTyDialogKind;
    FDialogTitle: TTranslateString;
    FFilter: TTranslateString;
    FFilterIndex: Integer;
    FDefaultExt: string;
    FHideDirectories: Boolean;
    FInitialDir: string;
    FOnAcceptFileName: TTyAcceptFileNameEvent;
    FOnFolderChange: TNotifyEvent;
    FFileNameChangeLock: Integer;
    procedure SetFileName(const AValue: string);
    procedure SetHideDirectories(AValue: Boolean);
    { Puts FileName into the text -- its name only under HideDirectories. }
    procedure ShowFileName;
  protected
    { The dialog for AKind, set up from the properties -- the file name, InitialDir, Filter /
      FilterIndex, DialogOptions, DialogTitle, DefaultExt -- with OnFolderChange hooked to
      DoFolderChange. The caller frees it. As LCL's, a descendant returns its own. }
    function CreateDialog(AKind: TTyDialogKind): TTyCustomFileDialog; virtual;
    { Shows ADialog; True when the user chose. ADialog.Execute here; the seam a test or a
      descendant that answers without a window overrides. }
    function ExecuteDialog(ADialog: TTyCustomFileDialog): Boolean; virtual;
    { Takes the chosen file -- through OnAcceptFileName -- with the multiple selection
      (DialogFiles) and the filter the user left the dialog on. }
    procedure SaveDialogResult(AKind: TTyDialogKind; ADialog: TTyCustomFileDialog); virtual;
    { The button's click: OnButtonClick, then the dialog. }
    procedure ButtonClick; override;
    procedure DoFolderChange(Sender: TObject); virtual;
    { The text the user types is the file name, taken before OnChange runs (LCL's EditChange). }
    procedure EditChange; override;
    { The file icon, unless an image or a caption is set (then as TTyEditButton draws them). }
    procedure PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor); override;
    { The file icon is content: the button is as wide as it with the field's padding. }
    function ButtonContentWidth(APPI: Integer): Integer; override;

    property FileName: string read FFileName write SetFileName;
    property InitialDir: string read FInitialDir write FInitialDir;
    property OnAcceptFileName: TTyAcceptFileNameEvent read FOnAcceptFileName write FOnAcceptFileName;
    property OnFolderChange: TNotifyEvent read FOnFolderChange write FOnFolderChange;
    property DialogKind: TTyDialogKind read FDialogKind write FDialogKind default dkOpen;
    { The title and the filter are prose the user reads ("Images (*.png)|*.png"), so LCL's
      translator reaches them: TTranslateString, which it requires. }
    property DialogTitle: TTranslateString read FDialogTitle write FDialogTitle;
    property DialogOptions: TOpenOptions read FDialogOptions write FDialogOptions
      default DefaultOpenDialogOptions;
    property Filter: TTranslateString read FFilter write FFilter;
    property FilterIndex: Integer read FFilterIndex write FFilterIndex default 0;
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    { The text shows the file's name only; FileName keeps the whole path. }
    property HideDirectories: Boolean read FHideDirectories write SetHideDirectories default False;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Runs the dialog the button runs. Public and virtual, as LCL's. }
    procedure RunDialog; virtual;
    { The files of the last multiple selection (ofAllowMultiSelect), one per line; empty after
      a save dialog. }
    property DialogFiles: TStrings read FDialogFiles;
  end;

  { TTyFileNameEdit publishes TTyCustomFileNameEdit's properties; everything lives in TTyCustomFileNameEdit. }
  TTyFileNameEdit = class(TTyCustomFileNameEdit)
  published
    property FileName;
    property InitialDir;
    property OnAcceptFileName;
    property OnFolderChange;
    property DialogKind;
    property DialogTitle;
    property DialogOptions;
    property Filter;
    property FilterIndex;
    property DefaultExt;
    property HideDirectories;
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

{ TTyCustomFileNameEdit }

constructor TTyCustomFileNameEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDialogFiles := TStringList.Create;
  FDialogKind := dkOpen;
  FDialogOptions := DefaultOpenDialogOptions;
  FFilterIndex := 0;
  FHideDirectories := False;
end;

destructor TTyCustomFileNameEdit.Destroy;
begin
  inherited Destroy;
  FreeAndNil(FDialogFiles);
end;

procedure TTyCustomFileNameEdit.ShowFileName;
begin
  Inc(FFileNameChangeLock);
  try
    if FHideDirectories then
      Text := ExtractFileName(FFileName)
    else
      Text := FFileName;
  finally
    Dec(FFileNameChangeLock);
  end;
end;

procedure TTyCustomFileNameEdit.SetFileName(const AValue: string);
begin
  if FFileNameChangeLock > 0 then Exit;
  FFileName := AValue;
  ShowFileName;
end;

procedure TTyCustomFileNameEdit.SetHideDirectories(AValue: Boolean);
begin
  if FHideDirectories = AValue then Exit;
  FHideDirectories := AValue;
  { LCL only reads it on the next FileName write; here the text follows at once, so the
    property does the same whichever order a form file sets the two in. }
  if FFileName <> '' then ShowFileName;
end;

procedure TTyCustomFileNameEdit.EditChange;
begin
  inherited EditChange;
  if FFileNameChangeLock > 0 then Exit;
  Inc(FFileNameChangeLock);
  try
    { A bare name typed under HideDirectories stays in the folder FileName was in. }
    if FHideDirectories and (ExtractFilePath(Text) = '') then
      FFileName := ExtractFilePath(FFileName) + Text
    else
      FFileName := Text;
  finally
    Dec(FFileNameChangeLock);
  end;
end;

function TTyCustomFileNameEdit.CreateDialog(AKind: TTyDialogKind): TTyCustomFileDialog;
var
  dir: string;
begin
  case AKind of
    dkSave:        Result := TTySaveDialog.Create(Self);
    dkPictureSave: Result := TTySavePictureDialog.Create(Self);
    dkPictureOpen: Result := TTyOpenPictureDialog.Create(Self);
  else
    Result := TTyOpenDialog.Create(Self);
  end;
  if AKind in [dkSave, dkPictureSave] then Result.DefaultExt := FDefaultExt;
  { As LCL: a file name whose folder exists opens there; otherwise only its name goes in, so
    InitialDir decides where the dialog opens. }
  dir := ExtractFilePath(FFileName);
  if (dir <> '') and DirectoryExistsUTF8(dir) then
    Result.FileName := FFileName
  else
    Result.FileName := ExtractFileName(FFileName);
  Result.Options := FDialogOptions;
  Result.Filter := FFilter;
  Result.FilterIndex := FFilterIndex;
  if FInitialDir <> '' then
    Result.InitialDir := CleanAndExpandDirectory(FInitialDir)
  else
    Result.InitialDir := '';
  Result.Title := FDialogTitle;
  Result.OnFolderChange := @DoFolderChange;
end;

function TTyCustomFileNameEdit.ExecuteDialog(ADialog: TTyCustomFileDialog): Boolean;
begin
  Result := ADialog.Execute;
end;

procedure TTyCustomFileNameEdit.SaveDialogResult(AKind: TTyDialogKind;
  ADialog: TTyCustomFileDialog);
var
  fn: string;
begin
  FFilterIndex := ADialog.FilterIndex;
  fn := ADialog.FileName;
  { LCL asks OnAcceptFileName for an opened file only; a saved one is a chosen file name just
    the same, so it is asked for both. '' refuses the choice: nothing is written. }
  if (fn <> '') and Assigned(FOnAcceptFileName) then FOnAcceptFileName(Self, fn);
  if fn = '' then Exit;
  { DialogFiles first: assigning FileName fires OnChange, and a handler reads them there. }
  if AKind in [dkSave, dkPictureSave] then
    FDialogFiles.Clear
  else
    FDialogFiles.Assign(ADialog.Files);
  FileName := fn;
end;

procedure TTyCustomFileNameEdit.RunDialog;
var
  d: TTyCustomFileDialog;
  kind: TTyDialogKind;
begin
  kind := FDialogKind;
  d := CreateDialog(kind);
  try
    if ExecuteDialog(d) then SaveDialogResult(kind, d);
  finally
    d.Free;
  end;
end;

procedure TTyCustomFileNameEdit.ButtonClick;
begin
  inherited ButtonClick;   // OnButtonClick
  RunDialog;               // then FocusOnButtonClick, after the dialog (ClickButton), as LCL
end;

procedure TTyCustomFileNameEdit.DoFolderChange(Sender: TObject);
begin
  if Assigned(FOnFolderChange) then FOnFolderChange(Self);
end;

function TTyCustomFileNameEdit.ButtonContentWidth(APPI: Integer): Integer;
begin
  if HasOwnButtonContent then
    Result := inherited ButtonContentWidth(APPI)
  else
    Result := MulDiv(TyEditButtonIconSize, APPI, 96);
end;

procedure TTyCustomFileNameEdit.PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
begin
  if HasOwnButtonContent then
    inherited PaintButtonContent(APainter, ARect, AStyle, AInk)
  else
    TyDrawEditButtonIcon(APainter, ARect, ebiFile, AInk);
end;

end.
