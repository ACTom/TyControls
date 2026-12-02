unit message_contact_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, LCLType, LazUTF8,
  tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.Edit, tyControls.GlyphButtons, tyControls.CheckBox,
  tyControls.PageControl, tyControls.TabSheet, tyControls.Icons.Lucide, message_data,
  tyControls.Controller;

type
  TMessageContactDialog = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    Footer: TTyPanel;
    FooterRule: TTyPanel;
    CancelButton: TTyButton;
    ConfirmButton: TTyButton;
    DialogPages: TTyPageControl;
    AddPage: TTyTabSheet;
    AddIntro: TTyLabel;
    LookupEdit: TTyEdit;
    LookupButton: TTyGlyphButton;
    AddHint: TTyLabel;
    LookupStatus: TTyLabel;
    AddMatch: TTyPanel;
    AddAvatar: TTyLabel;
    AddName: TTyLabel;
    AddAccount: TTyLabel;
    AddMatchStatus: TTyLabel;
    NotePage: TTyTabSheet;
    NoteSubject: TTyLabel;
    NoteEdit: TTyEdit;
    NoteHint: TTyLabel;
    PermissionsPage: TTyTabSheet;
    PermissionsSubject: TTyLabel;
    AllowMomentsOption: TTyRadioButton;
    ChatOnlyOption: TTyRadioButton;
    PermissionsHint: TTyLabel;
    DetailsPage: TTyTabSheet;
    ProfileAvatar: TTyLabel;
    ProfileName: TTyLabel;
    ProfileID: TTyLabel;
    ProfileRule: TTyPanel;
    ProfileNoteLabel: TTyLabel;
    ProfileNote: TTyLabel;
    ProfileRegionLabel: TTyLabel;
    ProfileRegion: TTyLabel;
    ProfileBioLabel: TTyLabel;
    ProfileBio: TTyLabel;
    ProfileGroupsLabel: TTyLabel;
    ProfileGroups: TTyLabel;
    LucideIcons: TTyLucideIconFont;
    procedure FormCreate(Sender: TObject);
    procedure LookupChanged(Sender: TObject);
    procedure FindContact(Sender: TObject);
    procedure LookupKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FLookupContactAdded: Boolean;
    procedure ShowPage(APage: TTyTabSheet; const AConfirm: string);
  public
    function AddContact(AAlreadyAdded: Boolean): Boolean;
    function EditNote(const AName, ACurrent: string; out AUpdated: string): Boolean;
    function EditPermissions(const AName: string; ACurrent: Boolean; out AUpdated: Boolean): Boolean;
    function OpenProfile(const AContact: TContact; const AIdentity, ANote, AGroups: string): Boolean;
    procedure AfterConstruction; override;
  end;

implementation

uses
  modern_design_theme;

{$R *.lfm}

resourcestring
  rsAddToContacts = 'Add to contacts';
  rsLookupPrompt = 'Search for an account to add.';
  rsLookupNotFound = 'No demo account matches that ID or phone number.';
  rsLookupAlreadyAdded = 'Already in your contacts';
  rsLookupAvailable = 'Available to add';
  rsDialogCancel = 'Cancel';
  rsDialogClose = 'Close';
  rsDialogMessage = 'Message';
  rsSaveChanges = 'Save changes';

function PlainCaption(const AValue: string): string;
begin
  Result := StringReplace(AValue, '&', '&&', [rfReplaceAll]);
end;

function PhoneDigits(const AText: string): string;
var
  Character: Char;
begin
  Result := '';
  for Character in AText do
    if Character in ['0'..'9'] then Result := Result + Character
    else if not (Character in [' ', #9, '(', ')', '-', '+']) then Exit('');
end;

procedure TMessageContactDialog.FormCreate(Sender: TObject);
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(TyDefaultController);
  DialogPages.TabHeight := 0;
  LookupEdit.AccessibleName := LookupEdit.TextHint;
  NoteEdit.AccessibleName := NoteEdit.TextHint;
end;

procedure TMessageContactDialog.ShowPage(APage: TTyTabSheet; const AConfirm: string);
begin
  DialogPages.ActivePage := APage;
  Caption := APage.Caption;
  WindowBar.Caption := Caption;
  ConfirmButton.Caption := AConfirm;
  ConfirmButton.Visible := AConfirm <> '';
  ConfirmButton.Enabled := True;
  CancelButton.Caption := rsDialogCancel;
end;

procedure TMessageContactDialog.LookupChanged(Sender: TObject);
begin
  AddMatch.Visible := False;
  LookupStatus.Caption := rsLookupPrompt;
  LookupStatus.Visible := True;
  ConfirmButton.Enabled := False;
end;

procedure TMessageContactDialog.FindContact(Sender: TObject);
var
  Query: string;
  Matched: Boolean;
begin
  Query := UTF8LowerCase(Trim(LookupEdit.Text));
  if Query = '' then
  begin
    LookupChanged(Sender);
    Exit;
  end;
  Matched := (Query = Contacts[LookupContact].Handle) or
    (Query = UTF8LowerCase(Contacts[LookupContact].Name)) or
    (PhoneDigits(Query) = PhoneDigits(LookupPhone));
  AddMatch.Visible := Matched;
  LookupStatus.Visible := not Matched;
  LookupStatus.Caption := rsLookupNotFound;
  ConfirmButton.Enabled := Matched and not FLookupContactAdded;
  if FLookupContactAdded then AddMatchStatus.Caption := rsLookupAlreadyAdded
  else AddMatchStatus.Caption := rsLookupAvailable;
end;

procedure TMessageContactDialog.LookupKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then Exit;
  Key := 0;
  FindContact(Sender);
end;

function TMessageContactDialog.AddContact(AAlreadyAdded: Boolean): Boolean;
begin
  ShowPage(AddPage, rsAddToContacts);
  FLookupContactAdded := AAlreadyAdded;
  AddAvatar.Caption := Contacts[LookupContact].Monogram;
  AddAvatar.StyleClass := 'avatar-' + Contacts[LookupContact].Tone;
  AddName.Caption := PlainCaption(Contacts[LookupContact].Name);
  AddAccount.Caption := Format(rsContactID, [Contacts[LookupContact].Handle]);
  LookupEdit.Text := '';
  LookupChanged(LookupEdit);
  ActiveControl := LookupEdit;
  Result := (ShowModal = mrOK) and ConfirmButton.Enabled;
end;

function TMessageContactDialog.EditNote(const AName, ACurrent: string;
  out AUpdated: string): Boolean;
begin
  ShowPage(NotePage, rsSaveChanges);
  NoteSubject.Caption := PlainCaption(AName);
  NoteEdit.Text := ACurrent;
  ActiveControl := NoteEdit;
  Result := ShowModal = mrOK;
  if Result then AUpdated := Trim(NoteEdit.Text);
end;

function TMessageContactDialog.EditPermissions(const AName: string; ACurrent: Boolean;
  out AUpdated: Boolean): Boolean;
begin
  ShowPage(PermissionsPage, rsSaveChanges);
  PermissionsSubject.Caption := PlainCaption(AName);
  AllowMomentsOption.Checked := not ACurrent;
  ChatOnlyOption.Checked := ACurrent;
  if ACurrent then ActiveControl := ChatOnlyOption
  else ActiveControl := AllowMomentsOption;
  Result := ShowModal = mrOK;
  if Result then AUpdated := ChatOnlyOption.Checked;
end;

function TMessageContactDialog.OpenProfile(const AContact: TContact; const AIdentity,
  ANote, AGroups: string): Boolean;
begin
  if AContact.Kind = ckService then ShowPage(DetailsPage, '')
  else ShowPage(DetailsPage, rsDialogMessage);
  CancelButton.Caption := rsDialogClose;
  ProfileAvatar.Caption := AContact.Monogram;
  ProfileAvatar.StyleClass := 'avatar-' + AContact.Tone;
  ProfileName.Caption := PlainCaption(AContact.Name);
  ProfileID.Caption := PlainCaption(AIdentity);
  ProfileNote.Caption := PlainCaption(ANote);
  ProfileRegion.Caption := PlainCaption(AContact.Region);
  ProfileBio.Caption := PlainCaption(AContact.Detail);
  ProfileGroups.Caption := PlainCaption(AGroups);
  ActiveControl := CancelButton;
  Result := ShowModal = mrOK;
end;

procedure TMessageContactDialog.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
