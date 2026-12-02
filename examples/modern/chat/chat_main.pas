unit chat_main;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, Types, Controls, Forms, Graphics, Menus,
  tyControls.Badge, tyControls.CharImage, tyControls.ComboBox, tyControls.Edit, tyControls.Form,
  tyControls.GlyphButtons, tyControls.Icons.Lucide, tyControls.Memo, tyControls.Menu,
  tyControls.Panel, tyControls.Popover, tyControls.ScrollBox, tyControls.TreeView,
  tyControls.TyLabel, chat_data, chat_settings,
  tyControls.Controller;

type
  TAppearanceMode = (amLight, amDark, amSystem);

  TMessageView = record
    Bubble, Avatar: TTyPanel;
    Text, Meta: TTyLabel;
  end;

  TChatForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    ChatTitleBar: TTyTitleBar;
    ModeButton: TTyGlyphButton;
    AccentCombo: TTyComboBox;
    MainSurface, NavigationRail, AccountMark, ConversationSidebar, SidebarRule,
      SearchSurface, ChatWorkspace, ChatHeader, HeaderRule, InfoContent,
      Composer, ComposerRule: TTyPanel;
    MessagesButton, ContactsButton, MenuButton, InfoButton, EmojiButton,
      QuoteButton, SendButton: TTyGlyphButton;
    SearchGlyph: TTyCharImage;
    SearchEdit: TTyEdit;
    ConversationList, ContactsList: TTyTreeView;
    ConversationTitle, InfoDetail, ShortcutLabel: TTyLabel;
    History: TTyScrollBox;
    MessageInput: TTyMemo;
    UnreadBadge: TTyBadge;
    LucideIcons: TTyLucideIconFont;
    ContactIcons: TTyLucideImageList;
    MainMenuPopup, EmojiMenu: TTyPopupMenu;
    SettingsItem, MainMenuSeparator, QuitItem, SmileItem, HeartItem, SunItem, StarItem: TMenuItem;
    InfoPopover: TTyPopover;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShown(Sender: TObject);
    procedure ToggleAppearance(Sender: TObject);
    procedure ChooseAccent(Sender: TObject);
    procedure HistoryResize(Sender: TObject);
    procedure NavigationClick(Sender: TObject);
    procedure SearchChanged(Sender: TObject);
    procedure SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure WindowKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure RecentChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure DrawRecent(Sender: TTyCustomTreeView; ACanvas: TCanvas;
      Node: PTyTreeNode; Column: Integer; const ACellRect: TRect);
    procedure ContactActivated(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure ContactKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure GroupExpansionChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure ShowMenu(Sender: TObject);
    procedure ToggleConversationInfo(Sender: TObject);
    procedure ShowSmileMenu(Sender: TObject);
    procedure QuoteClick(Sender: TObject);
    procedure MemoChanged(Sender: TObject);
    procedure MemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SendClick(Sender: TObject);
    procedure OpenSettings(Sender: TObject);
    procedure QuitClick(Sender: TObject);
    procedure InsertSmile(Sender: TObject);
  private
    FSettings: TChatSettingsForm;
    FFlow, FDay: TTyPanel;
    FChats: TChats;
    FOrder: array[TChatId] of TChatId;
    FActive: TChatId;
    FViews: array of TMessageView;
    FGroupsExpanded: array[TContactGroup] of Boolean;
    FGroupNodes: array[TContactGroup] of TTyTreeNodeItem;
    FAppearanceMode: TAppearanceMode;
    FEnterSends, FShowingContacts, FUpdatingRecents, FUpdatingContacts: Boolean;

    function Px(AValue: Integer): Integer;
    procedure LayoutHistory;
    procedure RebuildHistory;
    procedure ScrollToLatest;
    procedure RefreshRecents;
    procedure RefreshContacts;
    procedure UpdateUnread;
    procedure OpenChat(AId: TChatId);
    procedure ShowContacts(AShow: Boolean);
    procedure UpdateShortcut;
    procedure ApplyAppearance;
    procedure ThemeChanged(Sender: TObject);
    procedure AppearanceChanged(Sender: TObject);
    procedure ShortcutChanged(Sender: TObject);
  public
    procedure AfterConstruction; override;
  end;

var
  ChatForm: TChatForm;

implementation

uses
  Math, SysUtils, LCLType, LazUTF8,
  modern_design_theme, tyControls.Painter, tyControls.ToggleSwitch,
  tyControls.Types;

{$R *.lfm}

const
  FontName = 'Microsoft YaHei UI';
  AccentSeeds: array[0..4] of string = ('', '#2067AB', '#1A765C', '#6951B2', '#97530F');

resourcestring
  rsMessageInput = 'Message input';
  rsToday = 'Today';
  rsEmptyChat = 'Send a message to start chatting';
  rsSearchContacts = 'Search contacts';
  rsSearchConversations = 'Search conversations';
  rsEnterSends = 'Enter to send. Shift+Enter for a new line.';
  rsCtrlEnterSends = 'Ctrl+Enter to send. Enter for a new line.';
  rsQuoteFormat = '"%s"';
  rsSwitchToLight = 'Switch to light mode';
  rsSwitchToDark = 'Switch to dark mode';
  rsDefaultAccent = 'Default';
  rsBlueAccent = 'Blue';
  rsJadeAccent = 'Jade';
  rsVioletAccent = 'Violet';
  rsAmberAccent = 'Amber';

function Panel(AParent: TWinControl; const AStyle: string): TTyPanel;
begin
  Result := TTyPanel.Create(AParent);
  Result.StyleClass := AStyle;
  Result.Parent := AParent;
end;

function LabelAt(AParent: TWinControl; const ACaption, AStyle: string): TTyLabel;
begin
  Result := TTyLabel.Create(AParent);
  Result.StyleClass := AStyle;
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.Layout := tlCenter;
  Result.Caption := ACaption;
end;

procedure SetAvatar(AAvatar: TTyPanel; const AInitial, ATone: string);
begin
  AAvatar.StyleOverride := 'background: var(' + ATone + ');';
  AAvatar.Caption := AInitial;
end;

function ChatFromNode(ATree: TTyCustomTreeView; ANode: PTyTreeNode;
  out AId: TChatId): Boolean;
var
  Item: TTyTreeNodeItem;
begin
  Item := ATree.NodeItem[ANode];
  Result := (Item <> nil) and (Item.Data <> nil);
  if Result then AId := PChat(Item.Data)^.Id;
end;

function ThemeColor(const AToken: string): TTyColor;
begin
  Result := TyDefaultController.Model.ResolveColorToken(AToken, TyRGB(160, 167, 151));
end;

function Solid(AColor: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := AColor;
end;

function TChatForm.Px(AValue: Integer): Integer;
begin
  Result := Scale96ToForm(AValue);
end;

procedure TChatForm.FormCreate(Sender: TObject);
var
  Id: TChatId;
  AvailableW, AvailableH: Integer;
  WorkArea: TRect;

begin
  AutoScale;
  WorkArea := Screen.WorkAreaRect;
  AvailableW := Max(1, WorkArea.Width - Px(48));
  AvailableH := Max(1, WorkArea.Height - Px(40));
  Constraints.MinWidth := Min(Constraints.MinWidth, AvailableW);
  Constraints.MinHeight := Min(Constraints.MinHeight, AvailableH);
  ClientWidth := Min(ClientWidth, AvailableW);
  ClientHeight := Min(ClientHeight, AvailableH);

  MessagesButton.AccessibleName := MessagesButton.Hint;
  ContactsButton.AccessibleName := ContactsButton.Hint;
  MenuButton.AccessibleName := MenuButton.Hint;
  InfoButton.AccessibleName := InfoButton.Hint;
  EmojiButton.AccessibleName := EmojiButton.Hint;
  QuoteButton.AccessibleName := QuoteButton.Hint;
  SendButton.AccessibleName := SendButton.Hint;
  MessageInput.AccessibleName := rsMessageInput;
  AccentCombo.AccessibleName := AccentCombo.Hint;
  AccentCombo.Items.BeginUpdate;
  try
    AccentCombo.Items[0] := rsDefaultAccent;
    AccentCombo.Items[1] := rsBlueAccent;
    AccentCombo.Items[2] := rsJadeAccent;
    AccentCombo.Items[3] := rsVioletAccent;
    AccentCombo.Items[4] := rsAmberAccent;
  finally
    AccentCombo.Items.EndUpdate;
  end;
  AccentCombo.ItemIndex := 0;

  SeedChats(FChats);
  for Id := Low(TChatId) to High(TChatId) do FOrder[Id] := Id;
  FActive := chScreening;
  FAppearanceMode := amDark;
  FEnterSends := True;
  FGroupsExpanded[cgStudio] := True;
  FGroupsExpanded[cgFriends] := True;
  ThemeChanged(Self);
  TyDefaultController.AddChangeListener(@ThemeChanged);
  ShowContacts(False);
  UpdateShortcut;
  OpenChat(FActive);
end;

procedure TChatForm.FormDestroy(Sender: TObject);
begin
  TyDefaultController.RemoveChangeListener(@ThemeChanged);
  if History <> nil then History.OnResize := nil;
end;

procedure TChatForm.FormShown(Sender: TObject);
begin
  LayoutHistory;
  ScrollToLatest;
end;

procedure TChatForm.HistoryResize(Sender: TObject);
begin
  LayoutHistory;
end;

procedure TChatForm.LayoutHistory;
var
  I, Y, W, X, MeasuredW, TextH, BubbleW, MaxW, InnerW, ViewH, PPI: Integer;
  Style: TTyStyleSet;
  LastWasVisible: Boolean;
begin
  if FFlow = nil then Exit;
  ViewH := History.ClientHeight;
  LastWasVisible := History.ScrollY + ViewH >= FFlow.Height - Px(2);
  // Reserve a scrollbar gutter so wrapping stays stable when the bar appears.
  W := Max(1, History.Width - Px(16));
  MaxW := Min(Px(475), Max(Px(140), W * 72 div 100));
  PPI := Font.PixelsPerInch;
  Style := TyDefaultController.Model.ResolveStyle('TyLabel', 'bubble-text', []);
  FDay.SetBounds((W - Px(54)) div 2, Px(12), Px(54), Px(22));
  Y := Px(47);
  for I := 0 to High(FViews) do
    with FViews[I] do
    begin
      TyMeasureTextBlock(FChats[FActive].Messages[I].Text, Style.FontName,
        Style.FontSize, Style.FontWeight, PPI, MaxW - Px(22),
        TyLineHeight(TyDefaultController), MeasuredW, TextH);
      BubbleW := EnsureRange(MeasuredW + Px(25), Px(48), MaxW);
      InnerW := BubbleW - Px(22);
      TyMeasureTextBlock(FChats[FActive].Messages[I].Text, Style.FontName,
        Style.FontSize, Style.FontWeight, PPI, InnerW,
        TyLineHeight(TyDefaultController), MeasuredW, TextH);
      if FChats[FActive].Messages[I].Mine then
      begin
        Avatar.SetBounds(W - Px(48), Y + Px(19), Px(31), Px(31));
        X := Avatar.Left - Px(9) - BubbleW;
        Meta.SetBounds(X + BubbleW - Px(92), Y, Px(92), Px(18));
      end
      else
      begin
        Avatar.SetBounds(Px(19), Y + Px(19), Px(31), Px(31));
        X := Avatar.Left + Avatar.Width + Px(9);
        Meta.SetBounds(X, Y, Max(BubbleW, Px(92)), Px(18));
      end;
      Bubble.SetBounds(X, Y + Px(19), BubbleW, TextH + Px(14));
      Text.SetBounds(Px(11), Px(7), InnerW, TextH);
      Inc(Y, Px(33) + Bubble.Height);
    end;
  FFlow.SetBounds(0, -History.ScrollY, W, Y + Px(5));
  History.UpdateScrollbars;
  if LastWasVisible then ScrollToLatest;
end;

procedure TChatForm.RebuildHistory;
var
  I: Integer;
  Empty: TTyLabel;
begin
  History.ScrollTo(0, 0);
  FreeAndNil(FFlow);
  FFlow := Panel(History, 'flow');
  FDay := Panel(FFlow, 'day');
  FDay.Caption := rsToday;
  SetLength(FViews, Length(FChats[FActive].Messages));
  if Length(FViews) = 0 then
  begin
    Empty := LabelAt(FFlow, rsEmptyChat, 'meta');
    Empty.SetBounds(Px(19), Px(49), Px(238), Px(22));
  end;
  for I := 0 to High(FViews) do
    with FChats[FActive].Messages[I], FViews[I] do
    begin
      Avatar := Panel(FFlow, 'avatar person');
      SetAvatar(Avatar, Initial, Tone);
      if Mine then
      begin
        Bubble := Panel(FFlow, 'outgoing');
        Meta := LabelAt(FFlow, Stamp, 'meta');
        Meta.Alignment := taRightJustify;
      end
      else
      begin
        Bubble := Panel(FFlow, 'incoming');
        Meta := LabelAt(FFlow, Author + '  ' + Stamp, 'meta');
      end;
      // TTyLabel interprets ampersands as mnemonics. Messages contain literal text.
      FViews[I].Text := LabelAt(Bubble,
        StringReplace(FChats[FActive].Messages[I].Text, '&', '&&', [rfReplaceAll]), 'bubble-text');
      if Mine then FViews[I].Text.StyleClass := 'bubble-text outgoing-text';
      FViews[I].Text.WordWrap := True;
    end;
  QuoteButton.Enabled := Length(FViews) > 0;
  LayoutHistory;
end;

procedure TChatForm.ScrollToLatest;
begin
  History.ScrollTo(0, History.ContentHeight);
end;

procedure TChatForm.RefreshRecents;
var
  Slot, Id: TChatId;
  Node, SelectedEntry: TTyTreeNodeItem;
  Query: string;
begin
  Query := UTF8LowerCase(Trim(SearchEdit.Text));
  SelectedEntry := nil;
  FUpdatingRecents := True;
  try
    ConversationList.Items.BeginUpdate;
    try
      ConversationList.Items.Clear;
      for Slot := Low(TChatId) to High(TChatId) do
      begin
        Id := FOrder[Slot];
        with FChats[Id] do
          if InRecents and ((Query = '') or
            (Pos(Query, UTF8LowerCase(Name + ' ' + Preview(FChats[Id]))) > 0)) then
          begin
            Node := ConversationList.Items.Add(nil, Name);
            Node.Data := @FChats[Id];
            if Id = FActive then SelectedEntry := Node;
          end;
      end;
    finally
      ConversationList.Items.EndUpdate;
    end;
    if SelectedEntry <> nil then ConversationList.Selected := SelectedEntry.Node;
  finally
    FUpdatingRecents := False;
  end;
end;

procedure TChatForm.RefreshContacts;
var
  Group: TContactGroup;
  Id: TChatId;
  Head, Node: TTyTreeNodeItem;
  Query, GroupName: string;
begin
  Query := UTF8LowerCase(Trim(SearchEdit.Text));
  FUpdatingContacts := True;
  try
    ContactsList.Items.BeginUpdate;
    try
      ContactsList.Items.Clear;
      for Group := cgStudio to cgFamily do
      begin
        Head := nil;
        FGroupNodes[Group] := nil;
        GroupName := ContactGroupName(Group);
        for Id := Low(TChatId) to High(TChatId) do
          if (FChats[Id].ContactGroup = Group) and ((Query = '') or
            (Pos(Query, UTF8LowerCase(FChats[Id].Name + ' ' + GroupName)) > 0)) then
          begin
            if Head = nil then
            begin
              Head := ContactsList.Items.Add(nil, GroupName);
              Head.ImageName := TyIconFolder;
              Head.Expanded := (Query <> '') or FGroupsExpanded[Group];
              FGroupNodes[Group] := Head;
            end;
            Node := ContactsList.Items.AddChild(Head, FChats[Id].Name);
            Node.ImageName := TyIconUserRound;
            Node.Data := @FChats[Id];
          end;
      end;
    finally
      ContactsList.Items.EndUpdate;
    end;
  finally
    FUpdatingContacts := False;
  end;
end;

procedure TChatForm.DrawRecent(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect);
var
  Id: TChatId;
  P: TTyPainter;
  R: TRect;
  W, H, X, StampW, BadgeW: Integer;
begin
  if not ChatFromNode(Sender, Node, Id) then Exit;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ACellRect, Font.PixelsPerInch);
    with FChats[Id] do
    begin
      W := ACellRect.Right - ACellRect.Left;
      H := ACellRect.Bottom - ACellRect.Top;
      R := Rect(P.Scale(8), (H - P.Scale(36)) div 2, P.Scale(44), (H + P.Scale(36)) div 2);
      P.FillBackground(R, Solid(ThemeColor(Tone)), 11);
      P.DrawText(R, Initial, FontName, 12, 700, ThemeColor('--chat-avatar-ink'),
        taCenter, tlCenter, False);
      X := P.Scale(54);
      StampW := P.Scale(39);
      P.DrawText(Rect(X, P.Scale(8), W - StampW - P.Scale(10), P.Scale(30)),
        Name, FontName, 10, 700, ThemeColor('--chat-ink'), taLeftJustify, tlCenter, True);
      if Length(Messages) > 0 then
        P.DrawText(Rect(W - StampW - P.Scale(8), P.Scale(8), W - P.Scale(8), P.Scale(30)),
          Messages[High(Messages)].Stamp, FontName, 9, 400, ThemeColor('--chat-muted'),
          taRightJustify, tlCenter, False);
      BadgeW := 0;
      if Unread > 0 then
      begin
        BadgeW := P.Scale(18);
        R := Rect(W - BadgeW - P.Scale(8), P.Scale(33), W - P.Scale(8), P.Scale(50));
        P.FillBackground(R, Solid(ThemeColor('--chat-unread')), 8);
        P.DrawText(R, IntToStr(Unread), FontName, 9, 700, ThemeColor('--chat-unread-ink'),
          taCenter, tlCenter, False);
      end;
      P.DrawText(Rect(X, P.Scale(29), W - BadgeW - P.Scale(11), P.Scale(51)),
        Preview(FChats[Id]), FontName, 9, 400, ThemeColor('--chat-muted'),
        taLeftJustify, tlCenter, True);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TChatForm.UpdateUnread;
var
  Id: TChatId;
  Total: Integer;
begin
  Total := 0;
  for Id := Low(TChatId) to High(TChatId) do Inc(Total, FChats[Id].Unread);
  UnreadBadge.Value := Total;
  ConversationList.Invalidate;
end;

procedure TChatForm.OpenChat(AId: TChatId);
begin
  InfoPopover.Hide;
  FChats[FActive].Draft := MessageInput.Text;
  FActive := AId;
  with FChats[AId] do
  begin
    Unread := 0;
    InRecents := True;
    ConversationTitle.Caption := Name;
    InfoPopover.Title := Name;
    InfoDetail.Caption := Details;
    MessageInput.Text := Draft;
    MessageInput.CaretPos := UTF8Length(Draft);
  end;
  RebuildHistory;
  ScrollToLatest;
  UpdateUnread;
  MemoChanged(MessageInput);
end;

procedure TChatForm.ShowContacts(AShow: Boolean);
begin
  FShowingContacts := AShow;
  ConversationList.Visible := not AShow;
  ContactsList.Visible := AShow;
  MessagesButton.StyleClass := 'nav';
  ContactsButton.StyleClass := 'nav';
  if AShow then
  begin
    ContactsButton.StyleClass := 'nav nav-current';
    SearchEdit.TextHint := rsSearchContacts;
  end
  else
  begin
    MessagesButton.StyleClass := 'nav nav-current';
    SearchEdit.TextHint := rsSearchConversations;
  end;
  SearchEdit.AccessibleName := SearchEdit.TextHint;
  if SearchEdit.Text <> '' then SearchEdit.Text := ''
  else SearchChanged(SearchEdit);
end;

procedure TChatForm.NavigationClick(Sender: TObject);
begin
  if (Sender = ContactsButton) <> FShowingContacts then
    ShowContacts(Sender = ContactsButton);
end;

procedure TChatForm.SearchChanged(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  if FShowingContacts then RefreshContacts else RefreshRecents;
end;

procedure TChatForm.SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and (SearchEdit.Text <> '') then
  begin
    SearchEdit.Clear;
    Key := 0;
  end
  else if (Key in [VK_DOWN, VK_RETURN]) and not FShowingContacts and
    (ConversationList.Items.Count > 0) then
  begin
    ConversationList.SetFocus;
    ConversationList.Selected := ConversationList.Items[0].Node;
    Key := 0;
  end;
end;

procedure TChatForm.WindowKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_F) and (Shift = [ssCtrl]) then
  begin
    SearchEdit.SetFocus;
    SearchEdit.SelectAll;
    Key := 0;
  end;
end;

procedure TChatForm.RecentChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
var
  Id: TChatId;
begin
  if not FUpdatingRecents and ChatFromNode(Sender, Node, Id) and (Id <> FActive) then
    OpenChat(Id);
end;

procedure TChatForm.ContactActivated(Sender: TTyCustomTreeView; Node: PTyTreeNode);
var
  Id: TChatId;
begin
  if not ChatFromNode(Sender, Node, Id) then Exit;
  OpenChat(Id);
  ShowContacts(False);
  if Visible and MessageInput.CanFocus then MessageInput.SetFocus;
end;

procedure TChatForm.ContactKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then Exit;
  ContactActivated(ContactsList, ContactsList.FocusedNode);
  Key := 0;
end;

procedure TChatForm.GroupExpansionChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
var
  Item: TTyTreeNodeItem;
  Group: TContactGroup;
begin
  if FUpdatingContacts or (SearchEdit.Text <> '') then Exit;
  Item := Sender.NodeItem[Node];
  if Item = nil then Exit;
  for Group := cgStudio to cgFamily do
    if FGroupNodes[Group] = Item then
    begin
      FGroupsExpanded[Group] := Item.Expanded;
      Break;
    end;
end;

procedure TChatForm.ShowMenu(Sender: TObject);
var
  AtPoint: TPoint;
begin
  AtPoint := MenuButton.ClientToScreen(Point(Px(4), -Px(78)));
  MainMenuPopup.PopUp(AtPoint.X, AtPoint.Y);
end;

procedure TChatForm.ToggleConversationInfo(Sender: TObject);
begin
  if InfoPopover.Showing then InfoPopover.Hide
  else InfoPopover.Show;
end;

procedure TChatForm.UpdateShortcut;
begin
  if FEnterSends then ShortcutLabel.Caption := rsEnterSends
  else ShortcutLabel.Caption := rsCtrlEnterSends;
end;

procedure TChatForm.ApplyAppearance;
begin
  if FAppearanceMode = amSystem then
    TyDefaultController.Follow := tfFollowSystem
  else
  begin
    TyDefaultController.Follow := tfManual;
    if FAppearanceMode = amLight then TyDefaultController.Mode := 'light'
    else TyDefaultController.Mode := 'dark';
  end;
  ThemeChanged(Self);
end;

procedure TChatForm.ThemeChanged(Sender: TObject);
begin
  if TyDefaultController.Mode = 'dark' then
  begin
    ModeButton.GlyphName := 'sun';
    ModeButton.Hint := rsSwitchToLight;
  end
  else
  begin
    ModeButton.GlyphName := 'moon';
    ModeButton.Hint := rsSwitchToDark;
  end;
  ModeButton.AccessibleName := ModeButton.Hint;
  ApplyChromeTheme(TyDefaultController);
  if FSettings <> nil then FSettings.ApplyChromeTheme(TyDefaultController);
end;

procedure TChatForm.ToggleAppearance(Sender: TObject);
begin
  if TyDefaultController.Mode = 'dark' then FAppearanceMode := amLight
  else FAppearanceMode := amDark;
  ApplyAppearance;
end;

procedure TChatForm.ChooseAccent(Sender: TObject);
var
  Index: Integer;
  Seed: string;
begin
  Index := AccentCombo.ItemIndex;
  if (Index < Low(AccentSeeds)) or (Index > High(AccentSeeds)) then Exit;
  Seed := AccentSeeds[Index];
  if Seed = TyDefaultController.AccentOverride then Exit;
  if Seed = '' then TyDefaultController.ResetAccent
  else TyDefaultController.SetAccent(Seed);
end;

procedure TChatForm.OpenSettings(Sender: TObject);
begin
  FSettings := TChatSettingsForm.Create(Self);
  try
    FSettings.PopupParent := Self;
    FSettings.AppearanceCombo.ItemIndex := Ord(FAppearanceMode);
    FSettings.AppearanceCombo.OnChange := @AppearanceChanged;
    FSettings.SendOnEnter.Checked := FEnterSends;
    FSettings.SendOnEnter.OnChange := @ShortcutChanged;
    FSettings.ApplyChromeTheme(TyDefaultController);
    FSettings.ShowModal;
  finally
    FreeAndNil(FSettings);
  end;
end;

procedure TChatForm.AppearanceChanged(Sender: TObject);
var
  Index: Integer;
begin
  Index := TTyComboBox(Sender).ItemIndex;
  if (Index < Ord(Low(TAppearanceMode))) or (Index > Ord(High(TAppearanceMode))) then Exit;
  FAppearanceMode := TAppearanceMode(Index);
  ApplyAppearance;
end;

procedure TChatForm.ShortcutChanged(Sender: TObject);
begin
  FEnterSends := TTyToggleSwitch(Sender).Checked;
  UpdateShortcut;
end;

procedure TChatForm.QuitClick(Sender: TObject);
begin
  Close;
end;

procedure TChatForm.ShowSmileMenu(Sender: TObject);
var
  AtPoint: TPoint;
begin
  AtPoint := EmojiButton.ClientToScreen(Point(0, EmojiButton.Height));
  EmojiMenu.PopUp(AtPoint.X, AtPoint.Y);
end;

procedure TChatForm.InsertSmile(Sender: TObject);
begin
  MessageInput.SetFocus;
  MessageInput.SelText := TMenuItem(Sender).Caption;
end;

procedure TChatForm.QuoteClick(Sender: TObject);
begin
  MessageInput.SetFocus;
  MessageInput.SelText := Format(rsQuoteFormat, [Preview(FChats[FActive])]) + LineEnding;
end;

procedure TChatForm.MemoChanged(Sender: TObject);
begin
  if SendButton <> nil then SendButton.Enabled := Trim(MessageInput.Text) <> '';
end;

procedure TChatForm.MemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and ((FEnterSends and (Shift = [])) or
    (not FEnterSends and (Shift = [ssCtrl]))) then
  begin
    Key := 0;
    SendClick(MessageInput);
  end;
end;

procedure TChatForm.SendClick(Sender: TObject);
var
  MessageText: string;
  Slot: TChatId;
begin
  MessageText := Trim(MessageInput.Text);
  if MessageText = '' then Exit;
  AddMessage(FChats[FActive], rsSelfName, rsSelfInitial, ToneFern,
    FormatDateTime('hh:nn', Now), MessageText, True);
  FChats[FActive].Draft := '';
  MessageInput.Clear;

  // Move this chat to the front without changing the conversation identities.
  Slot := Low(TChatId);
  while FOrder[Slot] <> FActive do Inc(Slot);
  while Slot > Low(TChatId) do
  begin
    FOrder[Slot] := FOrder[Pred(Slot)];
    Dec(Slot);
  end;
  FOrder[Low(TChatId)] := FActive;
  if not FShowingContacts then RefreshRecents;
  RebuildHistory;
  ScrollToLatest;
  if Visible and MessageInput.CanFocus then MessageInput.SetFocus;
end;

procedure TChatForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
