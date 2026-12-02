unit mail_window;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, Forms, Controls, Graphics, Types, tyControls.Form, tyControls.Panel,
  tyControls.TyLabel, tyControls.CharImage, tyControls.Edit, tyControls.Button,
  tyControls.GlyphButtons, tyControls.Icons.Lucide, tyControls.Empty,
  tyControls.ScrollBox, tyControls.TreeView, tyControls.Memo, tyControls.Hint, tyControls.ComboBox,
  mail_data,
  tyControls.Controller;

type
  TMailAction = (maStar, maRead, maFile, maTrash);

  TMailWindow = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowChrome: TTyTitleBar;
    ModeButton: TTyGlyphButton;
    AccentPicker: TTyComboBox;
    MailIcons: TTyLucideIconFont;
    Hints: TTyHint;
    Workspace: TTyPanel;
    AppHeader: TTyPanel;
    HeaderBorder: TTyPanel;
    BrandTile: TTyPanel;
    BrandIcon: TTyCharImage;
    BrandName: TTyLabel;
    SearchBox: TTyPanel;
    SearchIcon: TTyCharImage;
    SearchEdit: TTyEdit;
    ClearSearchButton: TTyGlyphButton;
    AccountBadge: TTyPanel;
    AccountLabel: TTyLabel;
    FolderRail: TTyPanel;
    RailBorder: TTyPanel;
    WriteButton: TTyGlyphButton;
    FolderScroll: TTyScrollBox;
    FolderContents: TTyPanel;
    FolderLabel: TTyLabel;
    InboxButton: TTyGlyphButton;
    StarredButton: TTyGlyphButton;
    DraftsButton: TTyGlyphButton;
    SentButton: TTyGlyphButton;
    ArchiveButton: TTyGlyphButton;
    TrashButton: TTyGlyphButton;
    FolderFooter: TTyPanel;
    FooterBorder: TTyPanel;
    LocalIcon: TTyCharImage;
    LocalLabel: TTyLabel;
    MessageList: TTyPanel;
    ListBorder: TTyPanel;
    ListHeaderBorder: TTyPanel;
    ListTitle: TTyLabel;
    ListCount: TTyLabel;
    AllFilter: TTyButton;
    UnreadFilter: TTyButton;
    MessageTree: TTyTreeView;
    ReaderPane: TTyPanel;
    ReaderToolbar: TTyPanel;
    ReaderToolbarBorder: TTyPanel;
    ActionNotice: TTyLabel;
    StarAction: TTyGlyphButton;
    ReadAction: TTyGlyphButton;
    FileAction: TTyGlyphButton;
    TrashAction: TTyGlyphButton;
    EmptyReader: TTyEmpty;
    ReaderScroll: TTyScrollBox;
    MessageSheet: TTyPanel;
    MessageSubject: TTyLabel;
    LetterHeader: TTyPanel;
    SenderAvatar: TTyPanel;
    SenderLabel: TTyLabel;
    SenderAddress: TTyLabel;
    RecipientLabel: TTyLabel;
    DateLabel: TTyLabel;
    LetterLine: TTyPanel;
    MessageBody: TTyMemo;
    ReplyRow: TTyPanel;
    ReplyButton: TTyGlyphButton;
    procedure WindowCreate(Sender: TObject);
    procedure WindowShown(Sender: TObject);
    procedure WindowDestroy(Sender: TObject);
    procedure WorkspaceResized(Sender: TObject);
    procedure ToggleMode(Sender: TObject);
    procedure AccentChanged(Sender: TObject);
    procedure LayoutWorkspace(Sender: TObject);
    procedure FolderClick(Sender: TObject);
    procedure FilterClick(Sender: TObject);
    procedure SearchChanged(Sender: TObject);
    procedure SearchFocusChanged(Sender: TObject);
    procedure ClearSearch(Sender: TObject);
    procedure WindowKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure ListKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure SelectMessage(Sender: TTyCustomTreeView; ANode: PTyTreeNode);
    procedure DrawMessage(Sender: TTyCustomTreeView; ACanvas: TCanvas;
      ANode: PTyTreeNode; AColumn: Integer; const ACell: TRect);
    procedure RunAction(Sender: TObject);
    procedure WriteMail(Sender: TObject);
    procedure ReplyOrEdit(Sender: TObject);
  private
    Folders: array[TMailFolder] of TTyGlyphButton;
    FActions: array[TMailAction] of TTyGlyphButton;
    FStore: TMailStore;
    FFolder: TMailFolder;
    FActive: TMailMessage;
    FUnreadOnly, FUpdatingList, FReadRefreshQueued, FWorkspaceLayoutQueued: Boolean;
    function Px(AValue: Integer): Integer;
    procedure ApplyAppearance;
    procedure FinishWorkspaceLayout(AData: PtrInt);
    procedure FitLabel(ALabel: TTyLabel; const AText: string);
    procedure LayoutLetter;
    procedure OpenFolder(AFolder: TMailFolder; APreferred: TMailMessage = nil);
    procedure RefreshList(APreferred: TMailMessage; AKeepReading: Boolean = False);
    procedure RefreshBadges;
    procedure ShowMessage(AMessage: TMailMessage);
    procedure RefreshReadList(AData: PtrInt);
    procedure Compose(const ATitle: string; AFields: TMailFields; ADraft: TMailMessage);
  public
    procedure AfterConstruction; override;
  end;

var
  MailWindow: TMailWindow;

implementation

uses
  SysUtils, Math, LCLType, LazUTF8, BGRABitmap, tyControls.Types,
  modern_design_theme, tyControls.Painter, mail_compose;

{$R *.lfm}

const
  RecentTimeFormat = 'hh":"nn';
  AccentTokens: array[1..4] of string = ('--mail-blue', '--mail-jade', '--mail-violet', '--mail-amber');

resourcestring
  rsListDateFormat = 'mm"/"dd';
  rsReaderDateFormat = 'yyyy-mm-dd  hh":"nn';
  rsAccessibleSearch = 'Search mail in the current folder';
  rsAccessibleList = 'Message list';
  rsAccessibleBody = 'Message text';
  rsNoMatches = 'No matching messages';
  rsNoUnread = 'No unread messages';
  rsEmptyFolder = 'This folder is empty';
  rsOneMessage = '1 message';
  rsMessageCount = '%d messages';
  rsUnstar = 'Remove star';
  rsStar = 'Add star';
  rsMarkRead = 'Mark as read';
  rsMarkUnread = 'Mark as unread';
  rsArchive = 'Archive';
  rsBackToInbox = 'Move back to Inbox';
  rsRestore = 'Restore message';
  rsNoAddress = '(No address)';
  rsNoRecipient = 'No recipient';
  rsRecipientFormat = 'To: %s';
  rsEditDraft = 'Edit draft';
  rsReply = 'Reply';
  rsStarAdded = 'Star added';
  rsStarRemoved = 'Star removed';
  rsMarkedUnread = 'Marked as unread';
  rsMarkedRead = 'Marked as read';
  rsArchived = 'Archived';
  rsRestoredTo = 'Restored to %s';
  rsMovedToTrash = 'Moved to Trash';
  rsNewMessage = 'New message';
  rsReplyTitle = 'Reply to message';
  rsDraftSaved = 'Draft saved';
  rsSentLocally = 'Sent locally';
  rsSwitchToDark = 'Switch to dark mode';
  rsSwitchToLight = 'Switch to light mode';
  rsAccentDefault = 'Default';
  rsAccentBlue = 'Blue';
  rsAccentJade = 'Jade';
  rsAccentViolet = 'Violet';
  rsAccentAmber = 'Amber';

function DisplayCaption(const AText: string): string;
begin
  // Mail content uses literal ampersands. TyLabel treats a single ampersand as a mnemonic.
  Result := StringReplace(AText, '&', '&&', [rfReplaceAll]);
end;

function MessageAt(ATree: TTyCustomTreeView; ANode: PTyTreeNode): TMailMessage;
var
  Item: TTyTreeNodeItem;
begin
  Result := nil;
  if ANode = nil then Exit;
  Item := ATree.NodeItem[ANode];
  if Item <> nil then Result := TMailMessage(Item.Data);
end;

function MailColor(const AToken: string): TTyColor;
begin
  Result := TyDefaultController.Model.ResolveColorToken(AToken, TyRGB(89, 102, 102));
end;

function SolidFill(AColor: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := AColor;
end;

function ShortStamp(AStamp: TDateTime): string;
begin
  if Trunc(AStamp) = Date then Result := FormatDateTime(RecentTimeFormat, AStamp)
  else Result := FormatDateTime(rsListDateFormat, AStamp);
end;

procedure SetButtonDescription(AButton: TTyGlyphButton; const AName: string);
begin
  AButton.Hint := AName;
  AButton.AccessibleName := AName;
end;

function TMailWindow.Px(AValue: Integer): Integer;
begin
  Result := Scale96ToForm(AValue);
end;

procedure TMailWindow.ApplyAppearance;
var
  Styles: TTyCustomStyleController;
  PickedColor: string;
  Choice: Integer;
begin
  Styles := TyDefaultController;
  Choice := AccentPicker.ItemIndex;
  PickedColor := '';
  if (Choice >= Low(AccentTokens)) and (Choice <= High(AccentTokens)) then
    PickedColor := Styles.Model.ResolveToken(AccentTokens[Choice]);
  if Styles.AccentOverride <> PickedColor then
  begin
    if PickedColor = '' then Styles.ResetAccent
    else Styles.SetAccent(PickedColor);
  end;

  if Styles.Mode = 'dark' then
  begin
    ModeButton.GlyphName := TyIconSun;
    SetButtonDescription(ModeButton, rsSwitchToLight);
  end
  else
  begin
    ModeButton.GlyphName := TyIconMoon;
    SetButtonDescription(ModeButton, rsSwitchToDark);
  end;
  ApplyChromeTheme(Styles);
end;

procedure TMailWindow.ToggleMode(Sender: TObject);
begin
  if TyDefaultController.Mode = 'dark' then TyDefaultController.Mode := 'light'
  else TyDefaultController.Mode := 'dark';
  ApplyAppearance;
end;

procedure TMailWindow.AccentChanged(Sender: TObject);
begin
  if FStore <> nil then ApplyAppearance;
end;

procedure TMailWindow.FitLabel(ALabel: TTyLabel; const AText: string);
var
  Style: TTyStyleSet;
  Buffer: TBGRABitmap;
  DisplayText: string;
begin
  Style := TyDefaultController.Model.ResolveStyle('TyLabel', ALabel.StyleClass, []);
  DisplayText := AText;
  if TyMeasureRenderedTextWidth(AText, Style.FontName, Style.FontSize, Style.FontWeight,
    Font.PixelsPerInch) > ALabel.Width then
  begin
    Buffer := TBGRABitmap.Create(1, 1);
    try
      TyConfigureTextFont(Buffer, Style.FontName, Style.FontSize, Style.FontWeight, Font.PixelsPerInch);
      DisplayText := TyEllipsisFit(Buffer, AText, ALabel.Width);
    finally
      Buffer.Free;
    end;
  end;
  ALabel.Caption := DisplayCaption(DisplayText);
  ALabel.Hint := AText;
  ALabel.ShowHint := DisplayText <> AText;
end;

procedure TMailWindow.WindowCreate(Sender: TObject);
var
  WorkArea: TRect;
begin
  Folders[mfInbox] := InboxButton;
  Folders[mfStarred] := StarredButton;
  Folders[mfDrafts] := DraftsButton;
  Folders[mfSent] := SentButton;
  Folders[mfArchive] := ArchiveButton;
  Folders[mfTrash] := TrashButton;
  FActions[maStar] := StarAction;
  FActions[maRead] := ReadAction;
  FActions[maFile] := FileAction;
  FActions[maTrash] := TrashAction;
  ClearSearchButton.AccessibleName := ClearSearchButton.Hint;
  TrashAction.AccessibleName := TrashAction.Hint;
  SearchEdit.AccessibleName := rsAccessibleSearch;
  MessageTree.AccessibleName := rsAccessibleList;
  MessageBody.AccessibleName := rsAccessibleBody;
  AccountBadge.Caption := UTF8Copy(AccountName, 1, 1);
  AccountLabel.Caption := AccountName;
  AccountLabel.Hint := AccountAddress;
  AccentPicker.AccessibleName := AccentPicker.Hint;
  AccentPicker.Items[0] := rsAccentDefault;
  AccentPicker.Items[1] := rsAccentBlue;
  AccentPicker.Items[2] := rsAccentJade;
  AccentPicker.Items[3] := rsAccentViolet;
  AccentPicker.Items[4] := rsAccentAmber;

  AutoScale;
  ApplyAppearance;
  WorkArea := Screen.WorkAreaRect;
  ClientWidth := Min(ClientWidth, Max(1, WorkArea.Width - Px(36)));
  ClientHeight := Min(ClientHeight, Max(1, WorkArea.Height - Px(34)));
  Constraints.MinWidth := Min(Width, Px(816));
  Constraints.MinHeight := Min(Height, Px(532));
  FStore := TMailStore.Create;
  LayoutWorkspace(Workspace);
  OpenFolder(mfInbox);
end;

procedure TMailWindow.WindowShown(Sender: TObject);
begin
  LayoutWorkspace(Workspace);
end;

procedure TMailWindow.WindowDestroy(Sender: TObject);
begin
  Application.RemoveAsyncCalls(Self);
  FreeAndNil(FStore);
end;

procedure TMailWindow.WorkspaceResized(Sender: TObject);
begin
  if (FStore = nil) or FWorkspaceLayoutQueued or (csDestroying in ComponentState) then Exit;
  // Wait until the folder and reader scroll boxes have their new aligned widths.
  FWorkspaceLayoutQueued := True;
  Application.QueueAsyncCall(@FinishWorkspaceLayout, 0);
end;

procedure TMailWindow.FinishWorkspaceLayout(AData: PtrInt);
begin
  FWorkspaceLayoutQueued := False;
  LayoutWorkspace(Workspace);
end;

procedure TMailWindow.LayoutWorkspace(Sender: TObject);
var
  W, RailW, ListW, FooterH, NavW: Integer;
begin
  if (FStore = nil) or (csDestroying in ComponentState) then Exit;
  W := Workspace.ClientWidth;
  RailW := FolderRail.Constraints.MaxWidth;
  if W < Px(970) then RailW := Min(RailW, Px(163));
  ListW := Min(MessageList.Constraints.MaxWidth, Max(Px(235), W * 31 div 100));
  if W < Px(790) then ListW := Min(ListW, Max(Px(168), W - RailW - Px(307)));
  FolderRail.Width := RailW;
  MessageList.Width := ListW;
  ListCount.Visible := ListW >= Px(230);
  if ListCount.Visible then ListTitle.Width := Max(1, ListCount.Left - ListTitle.Left - Px(5))
  else ListTitle.Width := Max(1, ListW - 2 * ListTitle.Left);
  SearchBox.Left := RailW + Px(20);
  SearchBox.Width := Min(SearchBox.Constraints.MaxWidth, Max(Px(155), W - RailW - Px(141)));

  FolderFooter.Visible := FolderRail.ClientHeight >= Px(412);
  FooterH := 0;
  if FolderFooter.Visible then FooterH := FolderFooter.Height;
  FolderScroll.Height := Max(1, FolderRail.ClientHeight - FolderScroll.Top - FooterH - Px(4));
  NavW := FolderScroll.Width;
  if FolderScroll.Height < FolderContents.Height then Dec(NavW, Px(15));
  FolderContents.Width := Max(1, NavW);
  FolderScroll.UpdateScrollbars;
  LayoutLetter;
end;

procedure TMailWindow.LayoutLetter;
var
  SheetMargin, W, NameW, MeasuredW, TextH, AboveBody, BelowBody, MaxBodyH: Integer;
  BodyStyle: TTyStyleSet;
  Address, BodyText: string;
begin
  if FActive = nil then Exit;
  SheetMargin := Px(30);
  if ReaderScroll.Width < Px(455) then SheetMargin := Px(20);
  W := Min(Px(645), Max(1, ReaderScroll.Width - 2 * SheetMargin - Px(15)));

  MessageSheet.DisableAlign;
  try
    MessageSheet.Left := SheetMargin;
    MessageSheet.Width := W;
    MessageSubject.MeasureCaption(Font.PixelsPerInch, W, MeasuredW, TextH);
    MessageSubject.Height := Max(Px(32), TextH + Px(2));
    SenderLabel.Caption := DisplayCaption(FActive.SenderName);
    SenderLabel.MeasureCaption(Font.PixelsPerInch, 0, NameW, TextH);
    NameW := Min(NameW + Px(8), Max(1, (W - SenderLabel.Left) div 2));
    SenderLabel.Width := NameW;
    FitLabel(SenderLabel, FActive.SenderName);
    SenderAddress.Left := SenderLabel.Left + NameW;
    SenderAddress.Width := Max(1, W - SenderAddress.Left);
    FitLabel(SenderAddress, '<' + FActive.SenderAddress + '>');

    if W >= Px(488) then
    begin
      LetterHeader.Height := Px(58);
      DateLabel.Top := RecipientLabel.Top;
      RecipientLabel.Width := Max(1, W - RecipientLabel.Left - DateLabel.Width - Px(3));
    end
    else
    begin
      LetterHeader.Height := Px(75);
      DateLabel.Top := Px(48);
      RecipientLabel.Width := Max(1, W - RecipientLabel.Left);
    end;
    Address := FActive.Fields.Address;
    if Address = AccountAddress then Address := AccountName + ' <' + AccountAddress + '>';
    if Address = '' then Address := rsNoAddress;
    FitLabel(RecipientLabel, Format(rsRecipientFormat, [Address]));

    AboveBody := (MessageSheet.Top + ReaderScroll.ScrollY) + MessageSubject.Height +
      MessageSubject.BorderSpacing.Bottom + LetterHeader.Height + LetterLine.Height +
      LetterLine.BorderSpacing.Bottom;
    BelowBody := Px(15);
    if ReplyRow.Visible then
      Inc(BelowBody, ReplyRow.Height + ReplyRow.BorderSpacing.Top);
    // Long text scrolls inside the memo, keeping the painted sheet near viewport size.
    MaxBodyH := Max(Px(78), ReaderScroll.Height - AboveBody - BelowBody);
    BodyText := MailBody(FActive);
    TextH := MaxBodyH;
    if Length(BodyText) <= 1024 then
    begin
      BodyStyle := TyDefaultController.Model.ResolveStyle('TyMemo', MessageBody.StyleClass, []);
      TyMeasureTextBlock(BodyText, BodyStyle.FontName, BodyStyle.FontSize, BodyStyle.FontWeight,
        Font.PixelsPerInch, Max(1, W - Px(17)), TyLineHeight(TyDefaultController), MeasuredW, TextH);
    end;
    MessageBody.Height := Min(MaxBodyH, Max(Px(25), TextH + Px(8)));
    MessageSheet.Height := AboveBody - (MessageSheet.Top + ReaderScroll.ScrollY) +
      MessageBody.Height + BelowBody;
  finally
    MessageSheet.EnableAlign;
  end;
  ReaderScroll.UpdateScrollbars;
end;

procedure TMailWindow.OpenFolder(AFolder: TMailFolder; APreferred: TMailMessage);
begin
  FUpdatingList := True;
  try
    FFolder := AFolder;
    FUnreadOnly := False;
    SearchEdit.Text := '';
    ClearSearchButton.Visible := False;
  finally
    FUpdatingList := False;
  end;
  ActionNotice.Caption := '';
  FActive := nil;
  RefreshList(APreferred);
end;

procedure TMailWindow.RefreshList(APreferred: TMailMessage; AKeepReading: Boolean);
var
  I, VisibleCount: Integer;
  Message: TMailMessage;
  Row, First, SelectedRow: TTyTreeNodeItem;
  Query, EmptyText: string;
begin
  Query := Trim(SearchEdit.Text);
  VisibleCount := 0;
  First := nil;
  SelectedRow := nil;
  FUpdatingList := True;
  try
    MessageTree.Items.BeginUpdate;
    try
      MessageTree.Items.Clear;
      for I := 0 to FStore.Count - 1 do
      begin
        Message := FStore.Items[I];
        if not MatchesMail(Message, FFolder, Query,
          FUnreadOnly and not (AKeepReading and (Message = APreferred))) then Continue;
        Row := MessageTree.Items.Add(nil, MailSubject(Message));
        Row.Data := Message;
        Inc(VisibleCount);
        if First = nil then First := Row;
        if Message = APreferred then SelectedRow := Row;
      end;
    finally
      MessageTree.Items.EndUpdate;
    end;
    if SelectedRow = nil then SelectedRow := First;
    if SelectedRow <> nil then
    begin
      MessageTree.Selected := SelectedRow.Node;
      if SelectedRow = First then MessageTree.TopItem := SelectedRow.Node
      else MessageTree.ScrollIntoView(SelectedRow.Node);
    end;
  finally
    FUpdatingList := False;
  end;

  if Query <> '' then EmptyText := rsNoMatches
  else if FUnreadOnly then EmptyText := rsNoUnread
  else EmptyText := rsEmptyFolder;
  MessageTree.EmptyListMessage := EmptyText;
  EmptyReader.Description := EmptyText;
  if VisibleCount = 1 then ListCount.Caption := rsOneMessage
  else ListCount.Caption := Format(rsMessageCount, [VisibleCount]);
  if SelectedRow <> nil then ShowMessage(TMailMessage(SelectedRow.Data))
  else ShowMessage(nil);
  RefreshBadges;
end;

procedure TMailWindow.RefreshBadges;
var
  Folder: TMailFolder;
  Count: Integer;
begin
  for Folder := Low(TMailFolder) to High(TMailFolder) do
  begin
    if Folder = FFolder then Folders[Folder].StyleClass := 'mail-folder mail-folder-current'
    else Folders[Folder].StyleClass := 'mail-folder';
    Count := 0;
    case Folder of
      mfInbox: Count := FStore.UnreadOf(Folder);
      mfDrafts: Count := FStore.CountOf(Folder);
    end;
    Folders[Folder].BadgeValue := Count;
    Folders[Folder].ShowBadge := Count > 0;
  end;
  ListTitle.Caption := Folders[FFolder].Caption;
  AllFilter.StyleClass := 'mail-filter';
  UnreadFilter.StyleClass := 'mail-filter';
  if FUnreadOnly then UnreadFilter.StyleClass := 'mail-filter mail-filter-current'
  else AllFilter.StyleClass := 'mail-filter mail-filter-current';
  UnreadFilter.Enabled := not (FFolder in [mfDrafts, mfSent]);
  MessageTree.Invalidate;
end;

procedure TMailWindow.ShowMessage(AMessage: TMailMessage);
var
  Folder: TMailFolder;
  Tool: TMailAction;
  NewSelection: Boolean;
begin
  NewSelection := FActive <> AMessage;
  if NewSelection then ReaderScroll.ScrollTo(0, 0);
  FActive := AMessage;
  ReaderScroll.Visible := AMessage <> nil;
  EmptyReader.Visible := AMessage = nil;
  for Tool := Low(TMailAction) to High(TMailAction) do FActions[Tool].Enabled := AMessage <> nil;
  if AMessage = nil then Exit;

  Folder := AMessage.Folder;
  FActions[maStar].Enabled := not (Folder in [mfTrash, mfDrafts]);
  FActions[maRead].Enabled := Folder in [mfInbox, mfArchive];
  FActions[maFile].Enabled := Folder in [mfInbox, mfArchive, mfTrash];
  FActions[maTrash].Enabled := Folder <> mfTrash;
  FActions[maStar].StyleClass := 'mail-tool';
  if AMessage.Starred then
  begin
    FActions[maStar].StyleClass := 'mail-tool mail-starred';
    SetButtonDescription(FActions[maStar], rsUnstar);
  end
  else SetButtonDescription(FActions[maStar], rsStar);
  if AMessage.Unread then
  begin
    FActions[maRead].GlyphName := TyIconMailOpen;
    SetButtonDescription(FActions[maRead], rsMarkRead);
  end
  else
  begin
    FActions[maRead].GlyphName := TyIconMail;
    SetButtonDescription(FActions[maRead], rsMarkUnread);
  end;
  FActions[maFile].GlyphName := TyIconArchive;
  SetButtonDescription(FActions[maFile], rsArchive);
  case Folder of
    mfArchive:
      begin
        FActions[maFile].GlyphName := TyIconArchiveRestore;
        SetButtonDescription(FActions[maFile], rsBackToInbox);
      end;
    mfTrash:
      begin
        FActions[maFile].GlyphName := TyIconRotateCcw;
        SetButtonDescription(FActions[maFile], rsRestore);
      end;
  end;

  MessageSubject.Caption := DisplayCaption(MailSubject(AMessage));
  SenderAvatar.StyleClass := 'mail-avatar mail-' + AMessage.Tone;
  SenderAvatar.Caption := UTF8Copy(AMessage.SenderName, 1, 1);
  DateLabel.Caption := FormatDateTime(rsReaderDateFormat, AMessage.Stamp);
  if NewSelection then MessageBody.Text := MailBody(AMessage);

  ReplyRow.Visible := Folder in [mfInbox, mfArchive, mfDrafts];
  if Folder = mfDrafts then
  begin
    ReplyButton.Caption := rsEditDraft;
    ReplyButton.GlyphName := TyIconPencilLine;
  end
  else
  begin
    ReplyButton.Caption := rsReply;
    ReplyButton.GlyphName := TyIconReply;
  end;
  LayoutLetter;
end;

procedure TMailWindow.RefreshReadList(AData: PtrInt);
begin
  FReadRefreshQueued := False;
  if FUnreadOnly then RefreshList(FActive, True);
end;

procedure TMailWindow.SelectMessage(Sender: TTyCustomTreeView; ANode: PTyTreeNode);
var
  Message: TMailMessage;
begin
  if FUpdatingList or (FStore = nil) then Exit;
  Message := MessageAt(Sender, ANode);
  if (Message = nil) or ((Message = FActive) and not Message.Unread) then Exit;
  Message.Unread := False;
  ActionNotice.Caption := '';
  ShowMessage(Message);
  RefreshBadges;
  // Let the tree finish dispatching the node event before its Items can be rebuilt.
  if FUnreadOnly and not FReadRefreshQueued then
  begin
    FReadRefreshQueued := True;
    Application.QueueAsyncCall(@RefreshReadList, 0);
  end;
end;

procedure TMailWindow.DrawMessage(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  ANode: PTyTreeNode; AColumn: Integer; const ACell: TRect);
var
  Message: TMailMessage;
  P: TTyPainter;
  Star: TBGRABitmap;
  R: TRect;
  W, H, X, Weight, SubjectRight: Integer;
  Ink, Muted: TTyColor;
  FontName, SenderText: string;
begin
  Message := MessageAt(Sender, ANode);
  if Message = nil then Exit;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ACell, Font.PixelsPerInch);
    W := ACell.Width;
    H := ACell.Height;
    Ink := MailColor('--mail-ink');
    Muted := MailColor('--mail-muted');
    FontName := TyDefaultController.Model.ResolveStyle('TyTreeView', 'mail-rows', []).FontName;
    if Message = FActive then
      P.FillBackground(Rect(0, P.Scale(4), P.Scale(3), H - P.Scale(4)), SolidFill(MailColor('--mail-accent')), 1);
    if Message.Unread then
      P.FillBackground(Rect(P.Scale(8), P.Scale(22), P.Scale(14), P.Scale(28)),
        SolidFill(MailColor('--mail-accent')), 3);

    R := Rect(P.Scale(22), P.Scale(12), P.Scale(52), P.Scale(42));
    P.FillBackground(R, SolidFill(MailColor('--mail-' + Message.Tone)), 10);
    P.DrawText(R, UTF8Copy(Message.SenderName, 1, 1), FontName, 10, 700,
      MailColor('--mail-avatar-ink'), taCenter, tlCenter, False);
    SenderText := Message.SenderName;
    if Message.SenderAddress = AccountAddress then
    begin
      SenderText := Format(rsRecipientFormat, [Message.Fields.Address]);
      if Message.Fields.Address = '' then SenderText := rsNoRecipient;
    end;
    X := P.Scale(63);
    Weight := 400;
    if Message.Unread or (Message = FActive) then Weight := 700;
    P.DrawText(Rect(X, P.Scale(8), W - P.Scale(76), P.Scale(28)), SenderText,
      FontName, 10, Weight, Ink, taLeftJustify, tlCenter, True);
    P.DrawText(Rect(W - P.Scale(73), P.Scale(8), W - P.Scale(14), P.Scale(28)),
      ShortStamp(Message.Stamp), FontName, 9, 400, Muted, taRightJustify, tlCenter, False);

    SubjectRight := W - P.Scale(14);
    if Message.Starred then
    begin
      Star := MailIcons.RenderGlyph(TyIconStar, P.Scale(15), MailColor('--mail-star'));
      try
        P.DrawGlyphBitmap(Rect(W - P.Scale(29), P.Scale(33), SubjectRight, P.Scale(48)), Star);
      finally
        Star.Free;
      end;
      Dec(SubjectRight, P.Scale(21));
    end;
    P.DrawText(Rect(X, P.Scale(29), SubjectRight, P.Scale(50)), MailSubject(Message),
      FontName, 10, Weight, Ink, taLeftJustify, tlCenter, True);
    P.DrawText(Rect(X, P.Scale(51), W - P.Scale(14), P.Scale(69)), MailPreview(Message),
      FontName, 9, 400, Muted, taLeftJustify, tlCenter, True);
    P.FillBackground(Rect(P.Scale(15), H - P.Scale(1), W - P.Scale(15), H),
      SolidFill(MailColor('--mail-row-line')), 0);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TMailWindow.FolderClick(Sender: TObject);
begin
  if FFolder <> TMailFolder(TControl(Sender).Tag) then
    OpenFolder(TMailFolder(TControl(Sender).Tag));
end;

procedure TMailWindow.FilterClick(Sender: TObject);
begin
  if (Sender = UnreadFilter) = FUnreadOnly then Exit;
  FUnreadOnly := Sender = UnreadFilter;
  ActionNotice.Caption := '';
  RefreshList(FActive);
end;

procedure TMailWindow.SearchChanged(Sender: TObject);
begin
  if FUpdatingList or (FStore = nil) then Exit;
  ClearSearchButton.Visible := SearchEdit.Text <> '';
  ActionNotice.Caption := '';
  RefreshList(FActive);
end;

procedure TMailWindow.SearchFocusChanged(Sender: TObject);
begin
  if SearchEdit.Focused then SearchBox.StyleClass := 'mail-search mail-search-focus'
  else SearchBox.StyleClass := 'mail-search';
end;

procedure TMailWindow.ClearSearch(Sender: TObject);
begin
  if SearchEdit.CanFocus then SearchEdit.SetFocus;
  SearchEdit.Text := '';
end;

procedure TMailWindow.WindowKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AShift = [ssCtrl] then
    case AKey of
      VK_F:
        begin
          SearchEdit.SetFocus;
          SearchEdit.SelectAll;
          AKey := 0;
        end;
      VK_N:
        begin
          WriteMail(WriteButton);
          AKey := 0;
        end;
    end
  else if (AShift = []) and SearchEdit.Focused and (AKey = VK_ESCAPE) then
  begin
    ClearSearch(SearchEdit);
    AKey := 0;
  end;
end;

procedure TMailWindow.ListKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AShift <> [] then Exit;
  case AKey of
    VK_RETURN:
      begin
        SelectMessage(MessageTree, MessageTree.Selected);
        AKey := 0;
      end;
    VK_DELETE:
      if FActions[maTrash].Enabled then
      begin
        RunAction(FActions[maTrash]);
        AKey := 0;
      end;
  end;
end;

procedure TMailWindow.RunAction(Sender: TObject);
var
  Message: TMailMessage;
  Feedback: string;
begin
  Message := FActive;
  if Message = nil then Exit;
  case TMailAction(TControl(Sender).Tag) of
    maStar:
      begin
        Message.Starred := not Message.Starred;
        if Message.Starred then Feedback := rsStarAdded else Feedback := rsStarRemoved;
      end;
    maRead:
      begin
        Message.Unread := not Message.Unread;
        if Message.Unread then Feedback := rsMarkedUnread else Feedback := rsMarkedRead;
      end;
    maFile:
      if Message.Folder = mfInbox then
      begin
        FStore.Archive(Message);
        Feedback := rsArchived;
      end
      else
      begin
        FStore.Restore(Message);
        Feedback := Format(rsRestoredTo, [Folders[Message.Folder].Caption]);
      end;
    maTrash:
      begin
        FStore.Trash(Message);
        Feedback := rsMovedToTrash;
      end;
  end;
  RefreshList(Message);
  ActionNotice.Caption := Feedback;
end;

procedure TMailWindow.WriteMail(Sender: TObject);
begin
  Compose(rsNewMessage, Default(TMailFields), nil);
end;

procedure TMailWindow.ReplyOrEdit(Sender: TObject);
var
  Fields: TMailFields;
begin
  if FActive = nil then Exit;
  if FActive.Folder = mfDrafts then Compose(rsEditDraft, FActive.Fields, FActive)
  else
  begin
    Fields.Address := FActive.SenderAddress;
    Fields.Subject := ReplySubject(FActive.Fields.Subject);
    Fields.Body := '';
    Compose(rsReplyTitle, Fields, nil);
  end;
end;

procedure TMailWindow.Compose(const ATitle: string; AFields: TMailFields; ADraft: TMailMessage);
var
  Message: TMailMessage;
  Feedback: string;
begin
  case ComposeMail(Self, ATitle, AFields) of
    cmSave:
      begin
        Message := FStore.SaveDraft(ADraft, AFields);
        Feedback := rsDraftSaved;
      end;
    cmSend:
      begin
        Message := FStore.SendDraft(ADraft, AFields);
        Feedback := rsSentLocally;
      end;
  else
    Exit;
  end;
  if Message = nil then Exit;
  OpenFolder(Message.Folder, Message);
  ActionNotice.Caption := Feedback;
end;

procedure TMailWindow.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
