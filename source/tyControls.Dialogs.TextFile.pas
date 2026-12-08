unit tyControls.Dialogs.TextFile;
{$mode objfpc}{$H+}

{ #443 -- TTyOpenTextFileDialog and TTySaveTextFileDialog: the file dialogs with an encoding
  drop-down, as VCL's TOpenTextFileDialog and TSaveTextFileDialog (Vcl.ExtDlgs).

  The same file dialog (tyControls.Dialogs.FileDialog) with one row more: "Encoding:" and a
  drop-down of Encodings, below the file name, lined up with the file type. The dialog only
  asks; reading and writing the file in that encoding is the program's, with EncodingIndex.
  For the default list TyTextFileEncodingIds gives each item's LConvEncoding name.

  The row is the file dialog's extra row (TTyFileDialogForm.ExtraRowHeight / LayoutExtraRow),
  so ExtraControl still works here: it gets the part of the row left of "Encoding:". }

interface

uses
  Classes, SysUtils, Types, Math, Controls, Forms,
  tyControls.Dialogs, tyControls.Dialogs.FileDialog, tyControls.ComboBox, tyControls.TyLabel,
  tyControls.Controller, tyControls.StrConsts;

const
  { What each item of the default Encodings is to LConvEncoding (ConvertEncoding,
    EncodingUTF8, EncodingUTF8BOM, EncodingUCS2LE, EncodingUCS2BE, EncodingAnsi), item for
    item: what a program passes on with EncodingIndex when it kept the default list. }
  TyTextFileEncodingIds: array[0..4] of string = ('utf8', 'utf8bom', 'ucs2le', 'ucs2be', 'ansi');

{ The default Encodings, in the application's language: UTF-8, UTF-8 with BOM, UTF-16 LE,
  UTF-16 BE, ANSI (the system code page). AList is cleared first. }
procedure TyDefaultTextEncodings(AList: TStrings);

type
  { The file dialog form with the encoding row. }
  TTyTextFileDialogForm = class(TTyFileDialogForm)
  private
    FEncLabel: TTyLabel;
    FEncBox: TTyComboBox;
    FShowEncodings: Boolean;
    procedure SetShowEncodings(AValue: Boolean);
    function GetEncodings: TStrings;
    procedure SetEncodings(AValue: TStrings);
    function GetEncodingIndex: Integer;
    procedure SetEncodingIndex(AValue: Integer);
    { The row is there: asked for, and something to choose from. }
    function RowShown: Boolean;
    function FieldHeight: Integer;
  protected
    function ExtraRowHeight: Integer; override;
    procedure LayoutExtraRow(const ARow: TRect; AFieldH: Integer); override;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    { The encodings to choose from; the default list to begin with. }
    property Encodings: TStrings read GetEncodings write SetEncodings;
    { The one chosen, 0-based; -1 when Encodings is empty. }
    property EncodingIndex: Integer read GetEncodingIndex write SetEncodingIndex;
    { Whether the row is shown. It is not when Encodings is empty either. }
    property ShowEncodingList: Boolean read FShowEncodings write SetShowEncodings;
    { test seams }
    function EncodingBox: TTyComboBox;
    function EncodingLabel: TTyLabel;
  end;

  { An open dialog that asks for the encoding too. }
  TTyOpenTextFileDialog = class(TTyOpenDialog)
  private
    FEncodings: TStrings;
    FEncodingIndex: Integer;
    FShowEncodingList: Boolean;
    procedure SetEncodings(AValue: TStrings);
    function IsEncodingsStored: Boolean;
  protected
    function FormClass: TTyFileDialogFormClass; override;
    procedure FormBuilt(AForm: TTyFileDialogForm); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The file and, on top, the encoding the user chose. }
    procedure TakeResult(AForm: TTyFileDialogForm); override;
  published
    { The encodings the drop-down offers, one a line. The default list (TyDefaultTextEncodings,
      in the application's language) is not written into the form file; a list of your own is. }
    property Encodings: TStrings read FEncodings write SetEncodings stored IsEncodingsStored;
    { The encoding chosen: the one selected when the dialog opens, and on OK the one the user
      chose (a Cancel leaves it). 0-based into Encodings. }
    property EncodingIndex: Integer read FEncodingIndex write FEncodingIndex default 0;
    { Whether the dialog shows the encoding drop-down. }
    property ShowEncodingList: Boolean read FShowEncodingList write FShowEncodingList default True;
  end;

  { A save dialog that asks for the encoding too: the open one in save mode, as in VCL. }
  TTySaveTextFileDialog = class(TTyOpenTextFileDialog)
  protected
    function SaveMode: Boolean; override;
  end;

implementation

const
  cGap  = 8;    { the file dialog's gap between controls }
  cLblH = 20;   { the file dialog's label height }
  cLblW = 64;   { floor of a label's width (#248) }
  cRowH = 30;   { a field's height at classic density }

type
  TBoxAccess = class(TTyComboBox);

procedure TyDefaultTextEncodings(AList: TStrings);
begin
  AList.BeginUpdate;
  try
    AList.Clear;
    AList.Add(rsFdEncUtf8);
    AList.Add(rsFdEncUtf8Bom);
    AList.Add(rsFdEncUtf16LE);
    AList.Add(rsFdEncUtf16BE);
    AList.Add(rsFdEncAnsi);
  finally
    AList.EndUpdate;
  end;
end;

{ TTyTextFileDialogForm }

constructor TTyTextFileDialogForm.CreateNew(AOwner: TComponent; Num: Integer);
begin
  inherited CreateNew(AOwner, Num);
  FEncLabel := TTyLabel.Create(Self);
  FEncLabel.Parent := Self;
  FEncLabel.Caption := rsFdEncodingLbl;
  FEncBox := TTyComboBox.Create(Self);
  FEncBox.Parent := Self;
  FEncLabel.FocusControl := FEncBox;
  TyDefaultTextEncodings(FEncBox.Items);
  FEncBox.ItemIndex := 0;
  { Tab: after the file type, the last of the content (the strip follows by itself). }
  FEncBox.TabOrder := FilterBox.TabOrder + 1;
  FShowEncodings := True;
  ExtraRowChanged;
end;

function TTyTextFileDialogForm.EncodingBox: TTyComboBox;
begin
  Result := FEncBox;
end;

function TTyTextFileDialogForm.EncodingLabel: TTyLabel;
begin
  Result := FEncLabel;
end;

function TTyTextFileDialogForm.RowShown: Boolean;
begin
  Result := FShowEncodings and (FEncBox <> nil) and (FEncBox.Items.Count > 0);
end;

function TTyTextFileDialogForm.FieldHeight: Integer;
begin
  { The height of the fields of the rows above (TTyFileDialogForm.LayoutContent). }
  Result := Px(TyDensityHeight(Controller, cRowH));
end;

procedure TTyTextFileDialogForm.SetShowEncodings(AValue: Boolean);
begin
  if FShowEncodings = AValue then Exit;
  FShowEncodings := AValue;
  FEncLabel.Visible := RowShown;
  FEncBox.Visible := RowShown;
  ExtraRowChanged;
end;

function TTyTextFileDialogForm.GetEncodings: TStrings;
begin
  Result := FEncBox.Items;
end;

procedure TTyTextFileDialogForm.SetEncodings(AValue: TStrings);
var
  keep: Integer;
begin
  keep := FEncBox.ItemIndex;
  if AValue = nil then FEncBox.Items.Clear else FEncBox.Items.Assign(AValue);
  SetEncodingIndex(keep);
  FEncLabel.Visible := RowShown;
  FEncBox.Visible := RowShown;
  ExtraRowChanged;
end;

function TTyTextFileDialogForm.GetEncodingIndex: Integer;
begin
  Result := FEncBox.ItemIndex;
end;

procedure TTyTextFileDialogForm.SetEncodingIndex(AValue: Integer);
begin
  if FEncBox.Items.Count = 0 then
    AValue := -1
  else
    AValue := EnsureRange(AValue, 0, FEncBox.Items.Count - 1);
  FEncBox.ItemIndex := AValue;
end;

function TTyTextFileDialogForm.ExtraRowHeight: Integer;
begin
  Result := inherited ExtraRowHeight;
  if RowShown then Result := Max(Result, FieldHeight);
end;

procedure TTyTextFileDialogForm.LayoutExtraRow(const ARow: TRect; AFieldH: Integer);
var
  r: TRect;
  boxW, boxR, lblW, lblX, i: Integer;
begin
  r := ARow;
  if RowShown then
  begin
    { Under the file type: the box ends where its box ends and is at least as wide, wider
      when an encoding's name needs it; the label ends a gap before the box, as "File type:"
      does. }
    boxR := FilterBox.Left + FilterBox.Width;
    boxW := FilterBox.Width;
    for i := 0 to FEncBox.Items.Count - 1 do
      boxW := Max(boxW, TBoxAccess(FEncBox).FieldWidthFor(FEncBox.Items[i]));
    FEncBox.SetBounds(boxR - boxW, ARow.Top, boxW, AFieldH);
    lblW := WidthToShow(FEncLabel, cLblW);
    lblX := FEncBox.Left - Px(cGap) - lblW;
    FEncLabel.SetBounds(lblX, ARow.Top + (AFieldH - Px(cLblH)) div 2, lblW, Px(cLblH));
    r.Right := lblX - Px(cGap);
  end;
  inherited LayoutExtraRow(r, AFieldH);
end;

{ TTyOpenTextFileDialog }

constructor TTyOpenTextFileDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FEncodings := TStringList.Create;
  TyDefaultTextEncodings(FEncodings);
  FEncodingIndex := 0;
  FShowEncodingList := True;
end;

destructor TTyOpenTextFileDialog.Destroy;
begin
  FEncodings.Free;
  inherited Destroy;
end;

procedure TTyOpenTextFileDialog.SetEncodings(AValue: TStrings);
begin
  if AValue = nil then FEncodings.Clear else FEncodings.Assign(AValue);
end;

function TTyOpenTextFileDialog.IsEncodingsStored: Boolean;
var
  def: TStringList;
begin
  def := TStringList.Create;
  try
    TyDefaultTextEncodings(def);
    Result := FEncodings.Text <> def.Text;
  finally
    def.Free;
  end;
end;

function TTyOpenTextFileDialog.FormClass: TTyFileDialogFormClass;
begin
  Result := TTyTextFileDialogForm;
end;

procedure TTyOpenTextFileDialog.FormBuilt(AForm: TTyFileDialogForm);
var
  f: TTyTextFileDialogForm;
begin
  inherited FormBuilt(AForm);
  if not (AForm is TTyTextFileDialogForm) then Exit;   { a descendant's own form class }
  f := TTyTextFileDialogForm(AForm);
  f.Encodings := FEncodings;
  f.EncodingIndex := FEncodingIndex;
  f.ShowEncodingList := FShowEncodingList;
end;

procedure TTyOpenTextFileDialog.TakeResult(AForm: TTyFileDialogForm);
begin
  inherited TakeResult(AForm);
  if AForm is TTyTextFileDialogForm then
    FEncodingIndex := TTyTextFileDialogForm(AForm).EncodingIndex;
end;

{ TTySaveTextFileDialog }

function TTySaveTextFileDialog.SaveMode: Boolean;
begin
  Result := True;
end;

initialization
  RegisterClass(TTyOpenTextFileDialog);
  RegisterClass(TTySaveTextFileDialog);

end.
