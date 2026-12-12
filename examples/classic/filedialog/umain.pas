unit umain;

{ File-dialog demo -- four pairs of components:

  Plain    TTyOpenDialog / TTySaveDialog                 (places + list + look-in + filter + file name)
  Picture  TTyOpenPictureDialog / TTySavePictureDialog   (image preview on the right)
  Preview  TTyOpenPreviewDialog / TTySavePreviewDialog   (image/text preview on the right + custom OnPreview)

  Text     TTyOpenTextFileDialog / TTySaveTextFileDialog (encoding selection and file I/O)

  All eight are NON-VISUAL COMPONENTS dropped in umain.lfm: Title / Filter / FilterIndex / FileName /
  DefaultExt / Options and the OnShow / OnClose / OnCanClose / OnPreview events are Object-Inspector
  settings, exactly as you would wire them in your own form. The code below only fills in InitialDir
  (a runtime path) and handles the events.

  "Open" demonstrates multi-select (Options = ofFileMustExist + ofPathMustExist + ofAllowMultiSelect),
  starts on the second filter (FilterIndex = 2) and logs its OnShow / OnClose.
  "Save" demonstrates a default extension, overwrite confirmation (ofOverwritePrompt), a pre-filled
  FileName -- and OnCanClose, which can refuse the OK and keep the dialog open (tick the check box).
  The left pane of every dialog is the places pane; three of its switches are shown too: "Open"
  adds a heading of its own to the places (OnPlaces), "Save" pins a folder (PinnedFolders, a
  runtime path, so set in FormCreate) and "Save picture" asks for the folder tree of 3.x instead
  (LeftPane = fdpFolderTree, in the .lfm). The folder a dialog is accepted in shows up under
  "Recent" in the next one.
  "Open Preview" hooks up a custom OnPreview covering three of the preview box's render entry points:
  ShowMessage (a 0-byte file), ShowCustom + OnPaintPreview (owner-drawn, for .exe/.zip and friends)
  and ShowText (any other format with no built-in previewer).

  The last section calls the unit's LCL-parity global one-liners -- no component, just a var and a call.

  All six dialogs are the same custom-drawn TTyFileDialogForm assembled from flags: themed, cross-platform, and needing no image assets. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Forms, Controls,
  tyControls.Types, tyControls.Painter,
  tyControls.Controller, tyControls.Form, tyControls.TyLabel, tyControls.Button,
  tyControls.Memo, tyControls.Divider, tyControls.ComboBox, tyControls.ToggleSwitch, tyControls.BuiltinThemes,
  tyControls.CheckBox, tyControls.PaintPanel,
  tyControls.PreviewBox, tyControls.Dialogs.FileDialog, tyControls.Dialogs.TextFile,
  tyControls.PageControl, tyControls.TabSheet;

type
  TMainForm = class(TTyForm)
    TitleBar1: TTyTitleBar;
    DarkSwitch: TTyToggleSwitch;
    ThemeCombo: TTyComboBox;
    DivFile: TTyDivider;
    BtnOpen:  TTyButton;
    BtnSave:  TTyButton;
    ChkVetoSave: TTyCheckBox;
    ChkAutoRefresh: TTyCheckBox;
    DialogPages: TTyPageControl;
    BrowsePage: TTyTabSheet;
    TextPage: TTyTabSheet;
    LblTextNote: TTyLabel;
    BtnOpenText: TTyButton;
    BtnSaveText: TTyButton;
    TextMemo: TTyMemo;
    LblOpenNote: TTyLabel;
    LblSaveNote: TTyLabel;
    DivPic:   TTyDivider;
    BtnOpenPic: TTyButton;
    BtnSavePic: TTyButton;
    DivPrev:  TTyDivider;
    BtnOpenPrev: TTyButton;
    BtnSavePrev: TTyButton;
    LblPrevNote: TTyLabel;
    DivGlobal: TTyDivider;
    BtnGlobOpen: TTyButton;
    BtnGlobSave: TTyButton;
    BtnGlobOpenPic: TTyButton;
    BtnGlobSavePic: TTyButton;
    BtnGlobOpenPrev: TTyButton;
    BtnGlobSavePrev: TTyButton;
    ResultMemo: TTyMemo;
    { The dialog components are designed in umain.lfm. }
    DlgOpen:     TTyOpenDialog;
    DlgSave:     TTySaveDialog;
    DlgOpenPic:  TTyOpenPictureDialog;
    DlgSavePic:  TTySavePictureDialog;
    DlgOpenPrev: TTyOpenPreviewDialog;
    DlgSavePrev: TTySavePreviewDialog;
    DlgOpenText: TTyOpenTextFileDialog;
    DlgSaveText: TTySaveTextFileDialog;

    procedure FormCreate(Sender: TObject);
    procedure BtnOpenClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure ChkAutoRefreshChange(Sender: TObject);
    procedure BtnOpenTextClick(Sender: TObject);
    procedure BtnSaveTextClick(Sender: TObject);
    procedure BtnOpenPicClick(Sender: TObject);
    procedure BtnSavePicClick(Sender: TObject);
    procedure BtnOpenPrevClick(Sender: TObject);
    procedure BtnSavePrevClick(Sender: TObject);
    procedure BtnGlobOpenClick(Sender: TObject);
    procedure BtnGlobSaveClick(Sender: TObject);
    procedure BtnGlobOpenPicClick(Sender: TObject);
    procedure BtnGlobSavePicClick(Sender: TObject);
    procedure BtnGlobOpenPrevClick(Sender: TObject);
    procedure BtnGlobSavePrevClick(Sender: TObject);
    { Dialog lifecycle. Sender is the dialog component, as in LCL. }
    procedure DlgOpenShow(Sender: TObject);
    procedure DlgOpenClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure DlgSaveCanClose(Sender: TObject; var CanClose: Boolean);
    procedure DlgOpenPlaces(Sender: TObject; APlaces: TTyFilePlaces);
    procedure PreviewCustom(Sender: TObject; const AFileName: string;
      APreview: TTyPreviewBox; var AHandled: Boolean);
    procedure ThemeComboChange(Sender: TObject);
    procedure DarkSwitchChange(Sender: TObject);
  private
    FPreviewExt: string;   { what PreviewPaint stamps on the owner-drawn card }
    procedure Report(const ATitle: string; AOk: Boolean; ADlg: TTyCustomFileDialog);
    procedure PreviewPaint(Sender: TObject; APainter: TTyPainter; const AContent: TRect);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

resourcestring
  { Dialog titles, preview texts and result lines (patterns keep dialog syntax). }
  rsEmptyFile   = 'Empty file (0 bytes) — nothing to preview';
  rsCustomPrevFmt = 'Custom preview (OnPreview)' + LineEnding + LineEnding
    + 'File:%s' + LineEnding + 'Extension:%s' + LineEnding + LineEnding
    + 'This format has no built-in previewer; it is handled by the app''s OnPreview.'
    + LineEnding
    + 'In a real scenario you could decode it into a bitmap (ShowImage) or text (ShowText).';
  rsCancelSuffix = ':(cancel)';
  rsManyFmt      = '%s: %d item(s) selected';
  rsTitleOpen     = 'Open';
  rsTitleSave     = 'Save';
  rsTitleOpenPic  = 'Open picture';
  rsTitleSavePic  = 'Save picture';
  rsTitleOpenPrev = 'Open preview';
  rsTitleSavePrev = 'Save preview';
  rsTitleOpenText = 'Open text file';
  rsTitleSaveText = 'Save text file';
  rsTextSample = 'Try saving this text as UTF-8 or UTF-16.';
  rsTextOpened = 'Opened %s (%s)';
  rsTextSaved = 'Saved %s (%s)';
  rsTextReadError = 'Could not open the text file: %s';
  rsTextWriteError = 'Could not save the text file: %s';
  rsTextEncodingInvalid = 'Choose one of the listed encodings.';
  rsTextEncodingLoss = 'The selected encoding cannot represent all of this text.';
  rsOnShow  = '--- OnShow: the Open dialog is up ---';
  rsOnClose = '--- OnClose: the Open dialog is gone ---';
  rsVetoed  = 'Save: OnCanClose returned False — the dialog stays open';
  { OnPlaces: a heading of the example's own in the places pane, and the place under it. }
  rsPlacesGroup   = 'This example';
  rsPlaceProgram  = 'Program folder';
  rsFilterAll  = 'All files (*.*)|*.*';
  rsFilterText = 'Text (*.txt)|*.txt|All files (*.*)|*.*';

function ThemesDir: string;
var
  Dir: string;
  i: Integer;
begin
  Dir := ExtractFilePath(ExpandFileName(ParamStr(0)));
  for i := 1 to 8 do
  begin
    if DirectoryExists(Dir + 'themes') then Exit(Dir + 'themes' + PathDelim);
    Dir := ExtractFilePath(ExcludeTrailingPathDelimiter(Dir));
    if Dir = '' then Break;
  end;
  Result := 'themes' + PathDelim;
end;

{ Size of an existing file in bytes; -1 when it cannot be stat'ed. }
function FileSizeOf(const AFileName: string): Int64;
var
  sr: TSearchRec;
begin
  Result := -1;
  if FindFirst(AFileName, faAnyFile, sr) = 0 then
  begin
    Result := sr.Size;
    FindClose(sr);
  end;
end;

procedure TMainForm.FormCreate(Sender: TObject);
var
  home: string;
  i: Integer;
begin
  // Built-in themes are compiled in, so the switcher works without locating a themes/ folder.
  TyRegisterBuiltinThemes;
  TyDefaultController.ThemeName := 'default';
  for i := 0 to High(TyBuiltinThemeNames) do
    ThemeCombo.Items.Add(TyBuiltinThemeNames[i]);
  ThemeCombo.ItemIndex := ThemeCombo.Items.IndexOf('default');

  { Set the initial directory at runtime and keep the component settings in the .lfm. }
  home := ExcludeTrailingPathDelimiter(GetUserDir);
  DlgOpen.InitialDir     := home;
  DlgSave.InitialDir     := home;
  DlgOpenPic.InitialDir  := home;
  DlgSavePic.InitialDir  := home;
  DlgOpenPrev.InitialDir := home;
  DlgSavePrev.InitialDir := home;
  DlgOpenText.InitialDir := home;
  DlgSaveText.InitialDir := home;
  TextMemo.Text := 'Café · 中文' + LineEnding + rsTextSample;
  ChkAutoRefreshChange(ChkAutoRefresh);
  { A pinned folder is a runtime path too. It is listed under "Pinned" in the Save dialog. }
  DlgSave.PinnedFolders.Add(ExcludeTrailingPathDelimiter(GetTempDir));

  ApplyChromeTheme(TyDefaultController);
end;

{ The Open dialog has listed its places and is about to show them: the example puts its own
  folder first, under a heading of its own. APlaces can be added to, removed from, reordered. }
procedure TMainForm.DlgOpenPlaces(Sender: TObject; APlaces: TTyFilePlaces);
begin
  APlaces.Insert(0, ExtractFileDir(ExpandFileName(ParamStr(0))), rsPlacesGroup, rsPlaceProgram);
end;

{ Custom preview: the built-in path recognizes images and common text; here we demonstrate taking over the
  "unrecognized" formats (pkOther, e.g. .exe/.zip) -- and the preview box's three non-file render entry
  points. Set AHandled to skip the built-in dispatch. }
procedure TMainForm.PreviewCustom(Sender: TObject; const AFileName: string;
  APreview: TTyPreviewBox; var AHandled: Boolean);
var
  ext: string;
begin
  if (AFileName = '') or DirectoryExists(AFileName) then Exit;

  { ShowMessage -- a centred placeholder. A 0-byte file has nothing to show whatever its
    extension claims, so take it over before the built-in image/text dispatch runs. }
  if FileSizeOf(AFileName) = 0 then
  begin
    APreview.ShowMessage(rsEmptyFile);
    AHandled := True;
    Exit;
  end;

  { Images and known text formats keep the built-in preview. }
  if TyPreviewClassify(AFileName) <> pkOther then Exit;

  ext := LowerCase(ExtractFileExt(AFileName));
  if (ext = '.exe') or (ext = '.dll') or (ext = '.zip') or (ext = '.7z') or (ext = '.rar') then
  begin
    { ShowCustom -- owner-draw. The box switches to custom mode and hands its live TTyPainter
      to OnPaintPreview on every repaint, so the app renders the pane itself. }
    FPreviewExt := UpperCase(Copy(ext, 2, Length(ext)));
    APreview.OnPaintPreview := @PreviewPaint;
    APreview.ShowCustom;
    AHandled := True;
    Exit;
  end;

  { ShowText -- hand back a block of text instead of the "cannot preview" placeholder. }
  APreview.ShowText(Format(rsCustomPrevFmt,
    [ExtractFileName(AFileName), ExtractFileExt(AFileName)]));
  AHandled := True;
end;

{ The ShowCustom pane. Draw with the painter the box hands over -- never with the raw canvas:
  the painter composites into its own bitmap and blits it at EndPaint. }
procedure TMainForm.PreviewPaint(Sender: TObject; APainter: TTyPainter; const AContent: TRect);
var
  card: TRect;
  pad: Integer;
begin
  pad := APainter.Scale(8);
  card := Rect(AContent.Left + pad, AContent.Top + pad,
               AContent.Right - pad, AContent.Top + pad + APainter.Scale(90));
  APainter.StrokeBorder(card, 6, 1, TyRGBA($3B, $82, $F6, 220));
  APainter.DrawText(card, FPreviewExt, '', 22, 700,
    TyRGBA($3B, $82, $F6, 255), taCenter, tlCenter, False);
  APainter.DrawText(
    Rect(AContent.Left, card.Bottom + pad, AContent.Right, card.Bottom + pad + APainter.Scale(20)),
    'ShowCustom + OnPaintPreview', '', 10, 400,
    TyRGBA($6B, $72, $80, 255), taCenter, tlTop, False);
end;

procedure TMainForm.Report(const ATitle: string; AOk: Boolean; ADlg: TTyCustomFileDialog);
var
  i: Integer;
begin
  if not AOk then
  begin
    ResultMemo.Lines.Add(ATitle + rsCancelSuffix);
    Exit;
  end;
  if ADlg.Files.Count > 1 then
  begin
    ResultMemo.Lines.Add(Format(rsManyFmt, [ATitle, ADlg.Files.Count]));
    for i := 0 to ADlg.Files.Count - 1 do
      ResultMemo.Lines.Add('    ' + ADlg.Files[i]);
  end
  else
    ResultMemo.Lines.Add(ATitle + ':' + ADlg.FileName);
end;

procedure TMainForm.BtnOpenClick(Sender: TObject);
begin
  Report(rsTitleOpen, DlgOpen.Execute, DlgOpen);
end;

procedure TMainForm.BtnSaveClick(Sender: TObject);
begin
  Report(rsTitleSave, DlgSave.Execute, DlgSave);
end;

procedure TMainForm.ChkAutoRefreshChange(Sender: TObject);
var
  watchFolders: Boolean;
begin
  watchFolders := ChkAutoRefresh.Checked;
  DlgOpen.AutoRefresh := watchFolders;
  DlgSave.AutoRefresh := watchFolders;
  DlgOpenPic.AutoRefresh := watchFolders;
  DlgSavePic.AutoRefresh := watchFolders;
  DlgOpenPrev.AutoRefresh := watchFolders;
  DlgSavePrev.AutoRefresh := watchFolders;
  DlgOpenText.AutoRefresh := watchFolders;
  DlgSaveText.AutoRefresh := watchFolders;
end;

function TextFileEncoding(AIndex: Integer): TEncoding;
begin
  { The dialog only returns an encoding choice. TEncoding handles bytes and
    retains Unicode surrogate pairs when writing UTF-16. }
  if (AIndex < Low(TyTextFileEncodingIds)) or (AIndex > High(TyTextFileEncodingIds)) then
    raise EConvertError.Create(rsTextEncodingInvalid);
  case TyTextFileEncodingIds[AIndex] of
    'utf8', 'utf8bom': Result := TEncoding.UTF8;
    'ucs2le': Result := TEncoding.Unicode;
    'ucs2be': Result := TEncoding.BigEndianUnicode;
    'ansi': Result := TEncoding.ANSI;
  else
    raise EConvertError.Create(rsTextEncodingInvalid);
  end;
end;

procedure TMainForm.BtnOpenTextClick(Sender: TObject);
var
  stream: TMemoryStream;
  encoding: TEncoding;
  bytes, preamble: TBytes;
  index, start: Integer;
begin
  if not DlgOpenText.Execute then
  begin
    Report(rsTitleOpenText, False, DlgOpenText);
    Exit;
  end;

  stream := TMemoryStream.Create;
  try
    try
      index := DlgOpenText.EncodingIndex;
      encoding := TextFileEncoding(index);
      stream.LoadFromFile(DlgOpenText.FileName);
      bytes := nil;
      SetLength(bytes, stream.Size);
      if Length(bytes) > 0 then stream.ReadBuffer(bytes[0], Length(bytes));
      preamble := encoding.GetPreamble;
      start := 0;
      if (Length(preamble) > 0) and (Length(bytes) >= Length(preamble)) and
        CompareMem(@bytes[0], @preamble[0], Length(preamble)) then start := Length(preamble);
      TextMemo.Text := UTF8Encode(encoding.GetString(bytes, start, Length(bytes) - start));
      DlgSaveText.EncodingIndex := index;
      DlgSaveText.InitialDir := ExtractFileDir(DlgOpenText.FileName);
      ResultMemo.Lines.Add(Format(rsTextOpened,
        [ExtractFileName(DlgOpenText.FileName), DlgOpenText.Encodings[index]]));
    except
      on E: Exception do ResultMemo.Lines.Add(Format(rsTextReadError, [E.Message]));
    end;
  finally
    stream.Free;
  end;
end;

procedure TMainForm.BtnSaveTextClick(Sender: TObject);
var
  stream: TFileStream;
  encoding: TEncoding;
  bytes, preamble: TBytes;
  contents: UnicodeString;
  index: Integer;
begin
  if not DlgSaveText.Execute then
  begin
    Report(rsTitleSaveText, False, DlgSaveText);
    Exit;
  end;

  try
    index := DlgSaveText.EncodingIndex;
    encoding := TextFileEncoding(index);
    contents := UTF8Decode(TextMemo.Text);
    bytes := encoding.GetBytes(contents);
    if encoding.GetString(bytes) <> contents then
      raise EConvertError.Create(rsTextEncodingLoss);
    if TyTextFileEncodingIds[index] <> 'utf8' then preamble := encoding.GetPreamble;
    stream := TFileStream.Create(DlgSaveText.FileName, fmCreate);
    try
      if Length(preamble) > 0 then stream.WriteBuffer(preamble[0], Length(preamble));
      if Length(bytes) > 0 then stream.WriteBuffer(bytes[0], Length(bytes));
    finally
      stream.Free;
    end;
    DlgOpenText.FileName := DlgSaveText.FileName;
    DlgOpenText.EncodingIndex := index;
    ResultMemo.Lines.Add(Format(rsTextSaved,
      [ExtractFileName(DlgSaveText.FileName), DlgSaveText.Encodings[index]]));
  except
    on E: Exception do ResultMemo.Lines.Add(Format(rsTextWriteError, [E.Message]));
  end;
end;

procedure TMainForm.BtnOpenPicClick(Sender: TObject);
begin
  Report(rsTitleOpenPic, DlgOpenPic.Execute, DlgOpenPic);
end;

procedure TMainForm.BtnSavePicClick(Sender: TObject);
begin
  Report(rsTitleSavePic, DlgSavePic.Execute, DlgSavePic);
end;

procedure TMainForm.BtnOpenPrevClick(Sender: TObject);
begin
  Report(rsTitleOpenPrev, DlgOpenPrev.Execute, DlgOpenPrev);
end;

procedure TMainForm.BtnSavePrevClick(Sender: TObject);
begin
  Report(rsTitleSavePrev, DlgSavePrev.Execute, DlgSavePrev);
end;

{ ---------------------------------------------------------------------------
  Dialog lifecycle: OnShow / OnClose bracket every Execute, OnCanClose can veto it.
  --------------------------------------------------------------------------- }

procedure TMainForm.DlgOpenShow(Sender: TObject);
begin
  ResultMemo.Lines.Add(rsOnShow);
end;

procedure TMainForm.DlgOpenClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  ResultMemo.Lines.Add(rsOnClose);
end;

procedure TMainForm.DlgSaveCanClose(Sender: TObject; var CanClose: Boolean);
begin
  { The veto seam. Asked about an OK alone, as in LCL -- a Cancel always closes -- with the
    chosen name already in (Sender as TTySaveDialog).FileName. }
  if ChkVetoSave.Checked then
  begin
    CanClose := False;
    ResultMemo.Lines.Add(rsVetoed);
  end;
end;

{ ---------------------------------------------------------------------------
  The unit-level one-liners: no component, no owner, no properties -- a var and a call.
  --------------------------------------------------------------------------- }

procedure TMainForm.BtnGlobOpenClick(Sender: TObject);
var
  fn: string;
begin
  fn := '';
  if TyOpenDialog(fn, rsFilterAll) then
    ResultMemo.Lines.Add('TyOpenDialog(): ' + fn)
  else
    ResultMemo.Lines.Add('TyOpenDialog(): (cancel)');
end;

procedure TMainForm.BtnGlobSaveClick(Sender: TObject);
var
  fn: string;
begin
  fn := '';
  if TySaveDialog(fn, rsFilterText, 'txt') then
    ResultMemo.Lines.Add('TySaveDialog(): ' + fn)
  else
    ResultMemo.Lines.Add('TySaveDialog(): (cancel)');
end;

procedure TMainForm.BtnGlobOpenPicClick(Sender: TObject);
var
  fn: string;
begin
  fn := '';
  if TyOpenPictureDialog(fn) then
    ResultMemo.Lines.Add('TyOpenPictureDialog(): ' + fn)
  else
    ResultMemo.Lines.Add('TyOpenPictureDialog(): (cancel)');
end;

procedure TMainForm.BtnGlobSavePicClick(Sender: TObject);
var
  fn: string;
begin
  fn := '';
  if TySavePictureDialog(fn) then
    ResultMemo.Lines.Add('TySavePictureDialog(): ' + fn)
  else
    ResultMemo.Lines.Add('TySavePictureDialog(): (cancel)');
end;

procedure TMainForm.BtnGlobOpenPrevClick(Sender: TObject);
var
  fn: string;
begin
  fn := '';
  if TyOpenPreviewDialog(fn) then
    ResultMemo.Lines.Add('TyOpenPreviewDialog(): ' + fn)
  else
    ResultMemo.Lines.Add('TyOpenPreviewDialog(): (cancel)');
end;

procedure TMainForm.BtnGlobSavePrevClick(Sender: TObject);
var
  fn, ext: string;
begin
  fn := '';
  ext := 'txt';   { both parameters are var -- the call may rewrite them }
  if TySavePreviewDialog(fn, ext) then
    ResultMemo.Lines.Add('TySavePreviewDialog(): ' + fn)
  else
    ResultMemo.Lines.Add('TySavePreviewDialog(): (cancel)');
end;

procedure TMainForm.ThemeComboChange(Sender: TObject);
begin
  if ThemeCombo.ItemIndex < 0 then Exit;
  TyDefaultController.ThemeName := ThemeCombo.Items[ThemeCombo.ItemIndex];
  ApplyChromeTheme(TyDefaultController);   // re-theme the shell on every skin change
end;

procedure TMainForm.DarkSwitchChange(Sender: TObject);
begin
  // Flip the light/dark @mode axis (independent of which theme ThemeCombo picked).
  if DarkSwitch.Checked then
    TyDefaultController.Mode := 'dark'
  else
    TyDefaultController.Mode := 'light';
  ApplyChromeTheme(TyDefaultController);
end;

end.
