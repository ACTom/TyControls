unit tyControls.DB.RichEdit;
{$mode objfpc}{$H+}
{ The data-aware rich edit (#468): VCL's TDBRichEdit on the library's TTyRichEdit, in the shape of
  TTyDBMemo -- TTyCustomDBRichEdit holds the data link and all the code, TTyDBRichEdit publishes
  the rich edit's list and the data properties after it.

  WHAT IS IN THE FIELD. A blob or memo field holds the document as RTF, read and written through
  the rich edit's own LoadFromStream / SaveToStream: a field holding plain text (no RTF
  signature) is read as text and becomes a rich document, so it is written back as RTF once the
  user changes it -- VCL's TDBRichEdit does the same. With PlainText True the document is read
  and written as plain text. A wide memo field (ftWideMemo) goes through AsString, so its
  characters stay characters; any other blob through its bytes. A field that is not a blob (a
  string field) shows its text as plain text and takes the text back (Field.Text when the field
  has OnSetText, else AsString), as TTyDBMemo's does.

  WHAT IS AN EDIT. A change of the document that is not a load -- typing, a paste, a cut, a drop,
  an undo, the format bar -- puts the dataset in dsEdit and marks the link modified; it is
  written on EditingDone, when the control loses the focus, or by a Post made elsewhere. The keys
  that change the document (typing, Backspace, Delete, Enter, Tab with WantTabs, the cut, paste,
  undo and redo shortcuts) ask first and are dropped when the dataset cannot be edited (ReadOnly,
  a read-only field, AutoEdit off with nobody editing); a change no key gate sees (the context
  menu, a drop) is taken back, a turn of the message loop later, by showing the field again.
  Escape while editing shows the field again (VCL's FDataLink.Reset).

  AutoDisplay False leaves a blob field unloaded after a record change: the control shows the
  field's DisplayLabel in brackets until Enter, a double click or LoadMemo reads it -- for a
  form that shows many records with large documents. Lines and Text are not stored in a form
  file: the field is where the document lives.

  Only the rich edit's public API is used (LoadFromStream, SaveToStream, Text, Clear, PlainText,
  ReadOnly) and its protected virtual input methods. }
interface

uses
  Classes, SysUtils, Controls, LCLType, LMessages, DB, DBCtrls,
  tyControls.RichEdit, tyControls.DB.Common;

type
  TTyCustomDBRichEdit = class(TTyCustomRichEdit)
  private
    FDataLink: TFieldDataLink;
    FLoading: Boolean;
    FInUserEdit: Boolean;
    FAutoDisplay: Boolean;
    FFocusedDisplay: Boolean;
    { The control holds the field's document, not the '(Note)' stand-in (VCL's FMemoLoaded).
      Nothing is typed into, or written back from, a control that does not. }
    FMemoLoaded: Boolean;
    FResetQueued: Boolean;
    function GetDataField: string;
    function GetDataSource: TDataSource;
    function GetField: TField;
    function GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetAutoDisplay(AValue: Boolean);
    { Show AText as the document's plain text, as a load. }
    procedure ShowText(const AText: string);
    procedure DeferredReset(Data: PtrInt);
    procedure CMGetDataLink(var Message: TLMessage); message CM_GETDATALINK;
  protected
    function GetStyleTypeKey: string; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The link's two events: load the field, write it back. }
    procedure DataChange(Sender: TObject); virtual;
    procedure UpdateData(Sender: TObject); virtual;
    { A change of the document that is not a load: the user's edit (see the unit comment). }
    procedure DoChange; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;
    procedure DblClick; override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure EditingDone; override;
    { Read a blob field that AutoDisplay left unloaded. }
    procedure LoadMemo; virtual;
    function ExecuteAction(AAction: TBasicAction): Boolean; override;
    function UpdateAction(AAction: TBasicAction): Boolean; override;
    property Field: TField read GetField;
    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    { The rich edit's ReadOnly (the user's editing) and the link's: either keeps the field as
      it is. }
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property AutoDisplay: Boolean read FAutoDisplay write SetAutoDisplay default True;
    { Holds the field's document (False: the AutoDisplay stand-in, or no field). }
    property MemoLoaded: Boolean read FMemoLoaded;
  end;

  { TTyDBRichEdit publishes TTyCustomDBRichEdit's properties; everything lives in
    TTyCustomDBRichEdit. }
  TTyDBRichEdit = class(TTyCustomDBRichEdit)
  published
    property Version;
    property Align;
    property Anchors;
    property BorderSpacing;
    property Constraints;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property ParentShowHint;
    property PopupMenu;
    property TabOrder;
    property TabStop;
    property Action;
    property DragMode;
    property DragKind;
    property DragCursor;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property WrapMode;
    property Zoom;
    property ReadOnly;
    property DragDropEditing;
    property AcceptDrops;
    property WantTabs;
    property TextEncoding;
    property TextCodePage;
    property ScrollBarAutoHide;
    property CaretWhenReadOnly;
    property FocusOnClick;
    property AllowSelection;
    property ScrollBars;
    property AutoHeight;
    property PlainText;
    property ColorMode;
    property PaperColor;
    property OnChange;
    property OnSelectionChange;
    property OnModifiedChange;
    property OnZoomChange;
    property OnEditRefused;
    property OnLinkClick;
    property FollowBookmarkLinks;
    property OnFollowLink;
    property OnObjectClick;
    property OnObjectDblClick;
    property OnObjectResize;
    property OnDropFiles;
    property OnLoadProgress;
    property OnSaveProgress;
    property OnFindProgress;
    property OnFindDone;
    property OnReplaceDone;
    property OnFallbackFont;
    property OnContentSizeChange;
    property OnClick;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property OnShowHint;
    property OnPaint;
    property OnEditingDone;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property AutoDisplay;
    property DataField;
    property DataSource;
  end;

implementation

uses
  Forms, tyControls.StyleModel;

{ A field whose bytes are characters of its own encoding: read and written as a string. }
function IsWideMemo(AField: TField): Boolean;
begin
  Result := AField.DataType = ftWideMemo;
end;

{ ==================================================================== TTyCustomDBRichEdit == }

constructor TTyCustomDBRichEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csReplicatable];
  FAutoDisplay := True;
  FDataLink := TFieldDataLink.Create;
  FDataLink.Control := Self;
  FDataLink.OnDataChange := @DataChange;
  FDataLink.OnUpdateData := @UpdateData;
end;

destructor TTyCustomDBRichEdit.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  FDataLink.OnDataChange := nil;
  FDataLink.OnUpdateData := nil;
  FreeAndNil(FDataLink);
  inherited Destroy;
end;

function TTyCustomDBRichEdit.GetStyleTypeKey: string;
begin
  Result := 'TyDBRichEdit';
end;

function TTyCustomDBRichEdit.GetDataField: string;
begin
  Result := FDataLink.FieldName;
end;

function TTyCustomDBRichEdit.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

function TTyCustomDBRichEdit.GetField: TField;
begin
  Result := FDataLink.Field;
end;

function TTyCustomDBRichEdit.GetReadOnly: Boolean;
begin
  Result := FDataLink.ReadOnly;
end;

procedure TTyCustomDBRichEdit.SetDataField(const AValue: string);
begin
  FDataLink.FieldName := AValue;
end;

procedure TTyCustomDBRichEdit.SetDataSource(AValue: TDataSource);
begin
  ChangeDataSource(Self, FDataLink, AValue);
end;

procedure TTyCustomDBRichEdit.SetReadOnly(AValue: Boolean);
begin
  TTyCustomRichEdit(Self).ReadOnly := AValue;   // the user's editing...
  FDataLink.ReadOnly := AValue;                 // ...and the link's
end;

procedure TTyCustomDBRichEdit.SetAutoDisplay(AValue: Boolean);
begin
  if FAutoDisplay = AValue then Exit;
  FAutoDisplay := AValue;
  if FAutoDisplay then LoadMemo;
end;

procedure TTyCustomDBRichEdit.ShowText(const AText: string);
var
  was: Boolean;
begin
  was := FLoading;
  FLoading := True;
  try
    if Text <> AText then Text := AText;
  finally
    FLoading := was;
  end;
end;

procedure TTyCustomDBRichEdit.LoadMemo;
var
  f: TField;
  s: TStream;
  plain, was: Boolean;
begin
  f := FDataLink.Field;
  if FMemoLoaded or (f = nil) or not f.IsBlob then Exit;
  was := FLoading;
  FLoading := True;
  try
    if f.IsNull then
      Clear
    else
    begin
      { The document's PlainText is the application's: a load of a field holding plain text
        would set it (the document follows its file), and the field's next record is no
        file of that kind. Read by its content, then given back. }
      plain := PlainText;
      if IsWideMemo(f) then
        s := TStringStream.Create(f.AsString)
      else
        s := f.DataSet.CreateBlobStream(f, bmRead);
      try
        if (s = nil) or (s.Size = 0) then
          Clear
        else
          LoadFromStream(s, rfAuto);
      finally
        s.Free;
      end;
      if PlainText <> plain then PlainText := plain;
    end;
    FMemoLoaded := True;
  finally
    FLoading := was;
  end;
end;

procedure TTyCustomDBRichEdit.DataChange(Sender: TObject);
var
  f: TField;
  wasLoaded: Boolean;
begin
  if FInUserEdit then Exit;   // the dataset entering dsEdit for the user's change: keep it
  f := FDataLink.Field;
  if f = nil then
  begin
    FMemoLoaded := False;
    if csDesigning in ComponentState then ShowText(Name) else ShowText('');
    Exit;
  end;
  if f.IsBlob then
  begin
    { Loaded again while the record is edited and it was loaded (VCL's rule); else as
      AutoDisplay says. }
    wasLoaded := FMemoLoaded;
    FMemoLoaded := False;
    if FAutoDisplay or (FDataLink.Editing and wasLoaded) then
      LoadMemo
    else
      ShowText(Format('(%s)', [f.DisplayLabel]));
    Exit;
  end;
  { A string field: its text, as TTyDBEdit shows it -- the editable Text while focused. }
  if FFocusedDisplay and FDataLink.CanModify then ShowText(f.Text) else ShowText(f.DisplayText);
  FMemoLoaded := True;
end;

procedure TTyCustomDBRichEdit.UpdateData(Sender: TObject);
var
  f: TField;
  ms: TMemoryStream;
  s: TStream;
  data: RawByteString;
begin
  f := FDataLink.Field;
  if not FMemoLoaded or (f = nil) or not FDataLink.CanModify then Exit;
  if not f.IsBlob then
  begin
    if Assigned(f.OnSetText) then f.Text := Text else f.AsString := Text;
    Exit;
  end;
  ms := TMemoryStream.Create;
  try
    SaveToStream(ms, rfAuto);   // RTF for a rich document, text for a plain one
    if ms.Size = 0 then
    begin
      f.Clear;
      Exit;
    end;
    if IsWideMemo(f) then
    begin
      data := '';
      SetLength(data, ms.Size);
      Move(ms.Memory^, data[1], ms.Size);
      SetCodePage(data, CP_UTF8, False);
      f.AsString := data;
    end
    else
    begin
      s := f.DataSet.CreateBlobStream(f, bmWrite);
      try
        ms.Position := 0;
        s.CopyFrom(ms, ms.Size);
      finally
        s.Free;
      end;
    end;
  finally
    ms.Free;
  end;
end;

procedure TTyCustomDBRichEdit.DeferredReset(Data: PtrInt);
begin
  FResetQueued := False;
  if (FDataLink <> nil) and (FDataLink.Field <> nil) then FDataLink.Reset;
end;

procedure TTyCustomDBRichEdit.DoChange;
begin
  if not FLoading and not FInUserEdit and (FDataLink <> nil) and (FDataLink.Field <> nil)
    and not ([csLoading, csDestroying] * ComponentState <> []) then
  begin
    if FMemoLoaded and TyDBEditAllowed(FDataLink, FInUserEdit) then
      FDataLink.Modified
    else if not FResetQueued then
    begin
      { The change cannot stay (the dataset cannot be edited, or it went into the '(Note)'
        stand-in). The rich edit is still finishing the command that made it: the field is
        shown again once it has. }
      FResetQueued := True;
      Application.QueueAsyncCall(@DeferredReset, 0);
    end;
  end;
  inherited DoChange;
end;

{ Would AKey with AShift change the document in the rich edit's KeyDown? }
function KeyEdits(AKey: Word; AShift: TShiftState; AWantTabs: Boolean): Boolean;
begin
  case AKey of
    VK_BACK, VK_RETURN: Result := not (ssAlt in AShift);
    VK_DELETE: Result := not (ssAlt in AShift);
    VK_TAB: Result := AWantTabs and not (ssAlt in AShift);
    VK_X, VK_V, VK_Z, VK_Y: Result := AShift * [ssModifier, ssAlt] = [ssModifier];
    VK_INSERT: Result := AShift = [ssShift];   // Shift+Insert pastes
  else
    Result := False;
  end;
  if (AKey = VK_RETURN) and (ssModifier in AShift) then Result := False;   // left to the form
end;

procedure TTyCustomDBRichEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { Enter on the '(Note)' stand-in loads the document instead of making a paragraph. }
  if (Key = VK_RETURN) and (Shift = []) and not FMemoLoaded and (FDataLink.Field <> nil)
    and FDataLink.Field.IsBlob then
  begin
    LoadMemo;
    Key := 0;
    Exit;
  end;
  if (Key = VK_ESCAPE) and FDataLink.Editing then
  begin
    FDataLink.Reset;
    Key := 0;
    Exit;
  end;
  { A key that would change the document asks first (the user's ReadOnly the rich edit keeps
    itself, so with it nothing is asked of the dataset). }
  if not TTyCustomRichEdit(Self).ReadOnly and KeyEdits(Key, Shift, WantTabs)
    and not (FMemoLoaded and TyDBEditAllowed(FDataLink, FInUserEdit)) then
  begin
    if FDataLink.Field <> nil then
    begin
      Key := 0;
      Exit;
    end;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TTyCustomDBRichEdit.UTF8KeyPress(var UTF8Key: TUTF8Char);
begin
  if (UTF8Key <> '') and (UTF8Key[1] >= #32) and not TTyCustomRichEdit(Self).ReadOnly
    and (FDataLink.Field <> nil)
    and not (FMemoLoaded and TyDBKeyAllowed(FDataLink, UTF8Key, FInUserEdit)) then
  begin
    UTF8Key := '';
    Exit;
  end;
  inherited UTF8KeyPress(UTF8Key);
end;

procedure TTyCustomDBRichEdit.DblClick;
begin
  if not FMemoLoaded then LoadMemo;
  inherited DblClick;
end;

procedure TTyCustomDBRichEdit.DoEnter;
begin
  if not FFocusedDisplay then
  begin
    FFocusedDisplay := True;
    { A string field shows its editable Text while focused (the document's is the same). }
    if (FDataLink.Field <> nil) and not FDataLink.Field.IsBlob and not FDataLink.Editing then
      FDataLink.Reset;
  end;
  inherited DoEnter;
end;

procedure TTyCustomDBRichEdit.DoExit;
begin
  inherited DoExit;
  FFocusedDisplay := False;
  if (FDataLink = nil) or (csDestroying in ComponentState) then Exit;
  if FDataLink.Editing then
    FDataLink.UpdateRecord
  else if (FDataLink.Field <> nil) and not FDataLink.Field.IsBlob then
    FDataLink.Reset;
end;

procedure TTyCustomDBRichEdit.EditingDone;
begin
  if (FDataLink <> nil) and FDataLink.Editing then
    FDataLink.UpdateRecord;
  inherited EditingDone;
end;

procedure TTyCustomDBRichEdit.CMGetDataLink(var Message: TLMessage);
begin
  Message.Result := PtrUInt(FDataLink);
end;

procedure TTyCustomDBRichEdit.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
    DataSource := nil;
end;

function TTyCustomDBRichEdit.ExecuteAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited ExecuteAction(AAction)
    or ((FDataLink <> nil) and FDataLink.ExecuteAction(AAction));
end;

function TTyCustomDBRichEdit.UpdateAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited UpdateAction(AAction)
    or ((FDataLink <> nil) and FDataLink.UpdateAction(AAction));
end;

initialization
  RegisterClass(TTyDBRichEdit);
  TyTryRegisterTypeKeyParent('TyDBRichEdit', 'TyRichEdit');

finalization
  TyUnregisterTypeKeyParent('TyDBRichEdit');

end.
