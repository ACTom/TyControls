unit music_window;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, Controls, ExtCtrls, tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.Button, tyControls.GlyphButtons, tyControls.CharImage, tyControls.ComboBox,
  tyControls.Edit, tyControls.Image, tyControls.ImageCollection, tyControls.GridPanel,
  tyControls.ListView, tyControls.TrackBar, tyControls.Icons.Lucide,
  tyControls.Dialogs.FileDialog, tyControls.Controller, music_audio, music_library;

type
  TMusicAccent = (maDefault, maBlue, maJade, maRose, maAmber);

  TMusicForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    ThemeModeButton: TTyGlyphButton;
    AccentPicker: TTyComboBox;
    RootSurface: TTyPanel;
    NavigationBar: TTyPanel;
    MarkBackground: TTyLabel;
    AppMark: TTyCharImage;
    Wordmark: TTyLabel;
    AlbumsTab: TTyButton;
    TracksTab: TTyButton;
    SearchEdit: TTyEdit;
    OpenButton: TTyGlyphButton;
    NavigationRule: TTyPanel;
    PlaybackPanel: TTyPanel;
    PlaybackRule: TTyPanel;
    NowPlaying: TTyPanel;
    CoverPlaceholder: TTyCharImage;
    NowCover: TTyImage;
    NowTitle: TTyLabel;
    NowArtist: TTyLabel;
    VolumePanel: TTyPanel;
    VolumeButton: TTyGlyphButton;
    VolumeBar: TTyTrackBar;
    VolumeValue: TTyLabel;
    Transport: TTyPanel;
    TransportGrid: TTyGridPanel;
    TransportLead: TTyGridCell;
    TransportControls: TTyGridCell;
    PreviousButton: TTyGlyphButton;
    PlayButton: TTyGlyphButton;
    NextButton: TTyGlyphButton;
    TransportTail: TTyGridCell;
    ElapsedTime: TTyLabel;
    SeekBar: TTyTrackBar;
    TotalTime: TTyLabel;
    Workspace: TTyPanel;
    QueuePane: TTyPanel;
    QueueRule: TTyPanel;
    QueueHeading: TTyLabel;
    QueueCount: TTyLabel;
    QueueList: TTyListView;
    EmptyQueue: TTyLabel;
    QueueFooter: TTyPanel;
    QueueFooterRule: TTyPanel;
    QueueUp: TTyGlyphButton;
    QueueDown: TTyGlyphButton;
    QueueRemove: TTyGlyphButton;
    BrowserPane: TTyPanel;
    AlbumShelf: TTyPanel;
    CollectionHeading: TTyLabel;
    AlbumCount: TTyLabel;
    AlbumGrid: TTyGridPanel;
    RainCell: TTyGridCell;
    RainCard: TTyPanel;
    RainCover: TTyImage;
    RainPlaceholder: TTyCharImage;
    RainAlbum: TTyButton;
    RainArtist: TTyLabel;
    TideCell: TTyGridCell;
    TideCard: TTyPanel;
    TideCover: TTyImage;
    TidePlaceholder: TTyCharImage;
    TideAlbum: TTyButton;
    TideArtist: TTyLabel;
    LightCell: TTyGridCell;
    LightCard: TTyPanel;
    LightCover: TTyImage;
    LightPlaceholder: TTyCharImage;
    LightAlbum: TTyButton;
    LightArtist: TTyLabel;
    ShelfRule: TTyPanel;
    TrackPane: TTyPanel;
    TrackToolbar: TTyPanel;
    TrackHeading: TTyLabel;
    TrackCount: TTyLabel;
    QueueAlbumButton: TTyGlyphButton;
    AddTrackButton: TTyGlyphButton;
    PlayTrackButton: TTyGlyphButton;
    TrackList: TTyListView;
    EmptyTracks: TTyLabel;
    LibraryStatus: TTyLabel;
    LucideIcons: TTyLucideIconFont;
    CoverArt: TTyImageCollection;
    CoverImages: TTyVirtualImageList;
    OpenDialog: TTyOpenDialog;
    PlaybackTimer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ToggleAppearance(Sender: TObject);
    procedure AccentChanged(Sender: TObject);
    procedure BrowseClick(Sender: TObject);
    procedure AlbumClick(Sender: TObject);
    procedure SearchChanged(Sender: TObject);
    procedure OpenMusic(Sender: TObject);
    procedure TrackSelectionChanged(Sender: TObject; AIndex: Integer; ASelected: Boolean);
    procedure QueueSelectionChanged(Sender: TObject; AIndex: Integer; ASelected: Boolean);
    procedure TrackActivate(Sender: TObject; AIndex: Integer);
    procedure QueueActivate(Sender: TObject; AIndex: Integer);
    procedure QueueKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure QueueAlbum(Sender: TObject);
    procedure QueueTrack(Sender: TObject);
    procedure PlaySelectedTrack(Sender: TObject);
    procedure MoveQueueItem(Sender: TObject);
    procedure RemoveQueueItem(Sender: TObject);
    procedure TogglePlayback(Sender: TObject);
    procedure PreviousTrack(Sender: TObject);
    procedure NextTrack(Sender: TObject);
    procedure ToggleMute(Sender: TObject);
    procedure VolumeChanged(Sender: TObject);
    procedure SeekChanged(Sender: TObject);
    procedure PlaybackTick(Sender: TObject);
  private
    FPlayer: TMusicPlayer;
    FTracks: TTracks;
    FQueue: array of Integer;
    FQueuePosition: Integer;
    FAlbum: TAlbumId;
    FAlbumButtons: array[TAlbumId] of TTyButton;
    FAlbumTrackCount: array[TAlbumId] of Integer;
    FBrowseAlbums, FReady, FUpdatingTime, FSeekPending: Boolean;
    FSeekChangedAt: QWord;
    FLastVolume: Integer;
    procedure InitializeAppearance;
    procedure LoadCover(AAlbum: TAlbumId; AImage: TTyImage;
      APlaceholder: TTyCharImage; AArtist: TTyLabel);
    function TrackCover(const ATrack: TTrack): string;
    procedure SelectView(AAlbums: Boolean);
    procedure RefreshTracks;
    procedure RefreshQueue(ASelection: Integer);
    procedure UpdateTrackActions;
    procedure UpdateQueueActions;
    function SelectedTrack: Integer;
    function IsQueueIndex(AIndex: Integer): Boolean;
    procedure AppendToQueue(ATrack: Integer);
    procedure AppendLibraryTracks(const AAlbum: TAlbumId);
    procedure ChangeQueuePosition(AIndex: Integer; APlay: Boolean);
    procedure PlayLibraryTrack(ATrack: Integer);
    procedure RefreshPlayback;
    procedure RefreshTime;
    procedure CommitSeek;
    procedure AudioError;
  public
    procedure AfterConstruction; override;
  end;

var
  MusicForm: TMusicForm;

implementation

uses
  Forms, Graphics, SysUtils, Types, Math, LCLType, LazUTF8, LazFileUtils,
  modern_design_theme;

{$R *.lfm}

const
  DarkAccents: array[TMusicAccent] of string =
    ('', '#A9C8FF', '#96DCBC', '#F3B2CE', '#F1C481');
  LightAccents: array[TMusicAccent] of string =
    ('', '#3567AB', '#236B56', '#A33E65', '#8F5A22');
  ActiveMarker: string = '▸ ';

resourcestring
  rsSwitchToLight = 'Switch to light mode';
  rsSwitchToDark = 'Switch to dark mode';
  rsAccentDefault = 'Default';
  rsAccentBlue = 'Blue';
  rsAccentJade = 'Jade';
  rsAccentRose = 'Rose';
  rsAccentAmber = 'Amber';
  rsSearchAlbum = 'Search this album';
  rsSearchTracks = 'Search all tracks';
  rsTrackColumn = 'Track';
  rsArtistColumn = 'Artist';
  rsTimeColumn = 'Time';
  rsPlay = 'Play';
  rsPause = 'Pause';
  rsMute = 'Mute';
  rsUnmute = 'Unmute';
  rsNothingQueued = 'Nothing queued';
  rsAlbumCount = '%d albums';
  rsSingleTrack = '1 track';
  rsTrackCount = '%d tracks';
  rsAlbumTrackCount = '%s · %s';
  rsNoTracks = 'No tracks available. Open WAV files to add music.';
  rsNoMatches = 'No tracks match your search.';
  rsAddedToQueue = 'Added %s to the queue.';
  rsImportedTracks = 'Added %s to your library.';
  rsSkippedFiles = ' %d files were skipped.';
  rsNoNewFiles = 'Choose new, supported WAV files to add music.';
  rsFileUnavailable = 'This WAV file is unavailable. Check its location and format.';
  rsAudioUnavailable = 'Playback could not continue. Check the WAV file and the audio output.';
  rsPlatformUnavailable = 'WAV playback is available on Windows.';

procedure SetButtonHint(AButton: TTyGlyphButton; const AHint: string);
begin
  AButton.Hint := AHint;
  AButton.AccessibleName := AHint;
end;

function TimeText(AMilliseconds: Integer): string;
var
  Seconds: Integer;
begin
  Seconds := Max(0, AMilliseconds div 1000);
  Result := Format('%d:%.2d', [Seconds div 60, Seconds mod 60]);
end;

function TrackCountText(ACount: Integer): string;
begin
  if ACount = 1 then Result := rsSingleTrack
  else Result := Format(rsTrackCount, [ACount]);
end;

function LoadPicture(APicture: TPicture; const AFileName: string): Boolean;
begin
  Result := False;
  if not FileExistsUTF8(AFileName) then Exit;
  try
    APicture.LoadFromFile(AFileName);
    Result := Assigned(APicture.Graphic) and not APicture.Graphic.Empty;
  except
    { Artwork is optional. Keep the disc placeholder for unreadable images. }
    on E: Exception do APicture.Clear;
  end;
end;

procedure TMusicForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

procedure TMusicForm.FormCreate(Sender: TObject);
var
  WorkArea: TRect;
  Album: TAlbumId;
  I: Integer;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(Controller);
  AutoScale;
  WorkArea := Screen.WorkAreaRect;
  Constraints.MinWidth := Min(Constraints.MinWidth,
    Max(1, WorkArea.Width - Scale96ToForm(42)));
  Constraints.MinHeight := Min(Constraints.MinHeight,
    Max(1, WorkArea.Height - Scale96ToForm(40)));
  ClientWidth := Min(ClientWidth, Max(1, WorkArea.Width - Scale96ToForm(42)));
  ClientHeight := Min(ClientHeight, Max(1, WorkArea.Height - Scale96ToForm(40)));

  InitializeAppearance;
  PreviousButton.AccessibleName := PreviousButton.Hint;
  NextButton.AccessibleName := NextButton.Hint;
  QueueUp.AccessibleName := QueueUp.Hint;
  QueueDown.AccessibleName := QueueDown.Hint;
  QueueRemove.AccessibleName := QueueRemove.Hint;
  VolumeBar.AccessibleName := VolumeBar.Hint;
  SeekBar.AccessibleName := SeekBar.Hint;
  QueueList.AccessibleName := QueueHeading.Caption;
  TrackList.Column[1].Text := rsTrackColumn;
  TrackList.Column[2].Text := rsArtistColumn;
  TrackList.Column[3].Text := rsTimeColumn;
  FAlbumButtons[aiAfterRain] := RainAlbum;
  FAlbumButtons[aiTideglass] := TideAlbum;
  FAlbumButtons[aiLastLight] := LightAlbum;
  LoadCover(aiAfterRain, RainCover, RainPlaceholder, RainArtist);
  LoadCover(aiTideglass, TideCover, TidePlaceholder, TideArtist);
  LoadCover(aiLastLight, LightCover, LightPlaceholder, LightArtist);
  AlbumCount.Caption := Format(rsAlbumCount, [Length(FAlbumButtons)]);

  FPlayer := TMusicPlayer.Create;
  FQueuePosition := -1;
  LoadDemoTracks(FTracks);
  for I := 0 to High(FTracks) do
    Inc(FAlbumTrackCount[TAlbumId(FTracks[I].Album)]);
  for Album := Low(TAlbumId) to High(TAlbumId) do
    for I := 0 to High(FTracks) do
      if FTracks[I].Album = Ord(Album) then
      begin
        AppendToQueue(I);
        Break;
      end;
  FReady := True;
  SelectView(True);
  VolumeChanged(VolumeBar);
  ChangeQueuePosition(0, False);
end;

procedure TMusicForm.FormDestroy(Sender: TObject);
begin
  FReady := False;
  if PlaybackTimer <> nil then PlaybackTimer.Enabled := False;
  FreeAndNil(FPlayer);
end;

procedure TMusicForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Shift = [ssCtrl]) and (Key = VK_F) then
  begin
    SearchEdit.SetFocus;
    SearchEdit.SelectAll;
    Key := 0;
  end
  else if (Shift = [ssCtrl]) and (Key = VK_O) then
  begin
    Key := 0;
    OpenMusic(OpenButton);
  end;
end;

procedure TMusicForm.InitializeAppearance;
begin
  AccentPicker.Items[Ord(maDefault)] := rsAccentDefault;
  AccentPicker.Items[Ord(maBlue)] := rsAccentBlue;
  AccentPicker.Items[Ord(maJade)] := rsAccentJade;
  AccentPicker.Items[Ord(maRose)] := rsAccentRose;
  AccentPicker.Items[Ord(maAmber)] := rsAccentAmber;
  AccentPicker.ItemIndex := Ord(maDefault);
  AccentPicker.AccessibleName := AccentPicker.Hint;
  SetButtonHint(ThemeModeButton, rsSwitchToLight);
end;

procedure TMusicForm.ToggleAppearance(Sender: TObject);
begin
  if Controller.Mode = 'light' then
  begin
    Controller.Mode := 'dark';
    ThemeModeButton.GlyphName := 'sun';
    SetButtonHint(ThemeModeButton, rsSwitchToLight);
  end
  else
  begin
    Controller.Mode := 'light';
    ThemeModeButton.GlyphName := 'moon';
    SetButtonHint(ThemeModeButton, rsSwitchToDark);
  end;
  AccentChanged(AccentPicker);
end;

procedure TMusicForm.AccentChanged(Sender: TObject);
var
  Index: Integer;
begin
  if not FReady then Exit;
  Index := AccentPicker.ItemIndex;
  if (Index <= Ord(maDefault)) or (Index > Ord(High(TMusicAccent))) then
    Controller.ResetAccent
  else if Controller.Mode = 'light' then
    Controller.SetAccent(LightAccents[TMusicAccent(Index)])
  else
    Controller.SetAccent(DarkAccents[TMusicAccent(Index)]);
  ApplyChromeTheme(Controller);
end;

procedure TMusicForm.LoadCover(AAlbum: TAlbumId; AImage: TTyImage;
  APlaceholder: TTyCharImage; AArtist: TTyLabel);
var
  Album: TAlbum;
  Thumbnail: TPicture;
begin
  Album := AlbumInfo(AAlbum);
  FAlbumButtons[AAlbum].Caption := Album.Title;
  AArtist.Caption := Album.Artist;
  AImage.Hint := Album.Title;
  AImage.ShowHint := True;
  APlaceholder.Visible := not LoadPicture(AImage.Picture, AssetFile(Album.CoverName + '.jpg'));
  Thumbnail := TPicture.Create;
  try
    if LoadPicture(Thumbnail, AssetFile(Album.CoverName + '-thumb.jpg')) then
      CoverArt.AddPicture(Album.CoverName, Thumbnail);
  finally
    Thumbnail.Free;
  end;
end;

function TMusicForm.TrackCover(const ATrack: TTrack): string;
begin
  Result := 'disc-3';
  if ATrack.Album < 0 then Exit;
  Result := AlbumInfo(TAlbumId(ATrack.Album)).CoverName;
  if not CoverArt.Contains(Result) then Result := 'disc-3';
end;

procedure TMusicForm.SelectView(AAlbums: Boolean);
var
  Album: TAlbumId;
begin
  FBrowseAlbums := AAlbums;
  AlbumsTab.Down := AAlbums;
  TracksTab.Down := not AAlbums;
  AlbumShelf.Visible := AAlbums;
  QueueAlbumButton.Visible := AAlbums;
  for Album := Low(TAlbumId) to High(TAlbumId) do
    FAlbumButtons[Album].Down := FAlbum = Album;
  if AAlbums then SearchEdit.TextHint := rsSearchAlbum
  else SearchEdit.TextHint := rsSearchTracks;
  SearchEdit.AccessibleName := SearchEdit.TextHint;
  LibraryStatus.Caption := '';
  RefreshTracks;
end;

procedure TMusicForm.BrowseClick(Sender: TObject);
begin
  SelectView(Sender = AlbumsTab);
end;

procedure TMusicForm.AlbumClick(Sender: TObject);
begin
  FAlbum := TAlbumId(TControl(Sender).Tag);
  SelectView(True);
end;

procedure TMusicForm.SearchChanged(Sender: TObject);
begin
  if not FReady then Exit;
  LibraryStatus.Caption := '';
  RefreshTracks;
end;

procedure TMusicForm.OpenMusic(Sender: TObject);
var
  I, Added, Skipped: Integer;
begin
  if not OpenDialog.Execute then Exit;
  Added := 0;
  for I := 0 to OpenDialog.Files.Count - 1 do
    if ImportTrack(OpenDialog.Files[I], FTracks) then Inc(Added);
  Skipped := OpenDialog.Files.Count - Added;
  if Added = 0 then
    LibraryStatus.Caption := rsNoNewFiles
  else
  begin
    SearchEdit.Text := '';
    SelectView(False);
    LibraryStatus.Caption := Format(rsImportedTracks, [TrackCountText(Added)]);
    if Skipped > 0 then
      LibraryStatus.Caption := LibraryStatus.Caption + Format(rsSkippedFiles, [Skipped]);
  end;
end;

procedure TMusicForm.RefreshTracks;
var
  I, Track, Selection: Integer;
  FindText, Details: string;
  Album: TAlbum;
  Item: TTyListItem;
begin
  FindText := UTF8LowerCase(Trim(SearchEdit.Text));
  Track := SelectedTrack;
  Selection := -1;
  TrackList.Items.BeginUpdate;
  try
    TrackList.Items.Clear;
    for I := 0 to High(FTracks) do
    begin
      if FBrowseAlbums and (FTracks[I].Album <> Ord(FAlbum)) then Continue;
      if (FindText <> '') and (UTF8Pos(FindText,
        UTF8LowerCase(FTracks[I].Title + ' ' + FTracks[I].Artist)) = 0) then Continue;
      Item := TrackList.Items.Add;
      if FTracks[I].TrackNumber > 0 then
        Item.Caption := Format('%.2d', [FTracks[I].TrackNumber])
      else
        Item.Caption := '–';
      Item.SubItems.Add(FTracks[I].Title);
      Item.SubItems.Add(FTracks[I].Artist);
      Item.SubItems.Add(TimeText(FTracks[I].Duration));
      Item.Data := Pointer(PtrInt(I));
      if Track = I then Selection := Item.Index;
    end;
  finally
    TrackList.Items.EndUpdate;
  end;
  if (Selection < 0) and (TrackList.Items.Count > 0) then Selection := 0;
  TrackList.ItemIndex := Selection;
  TrackList.Visible := TrackList.Items.Count > 0;
  EmptyTracks.Visible := not TrackList.Visible;
  if FindText <> '' then EmptyTracks.Caption := rsNoMatches
  else EmptyTracks.Caption := rsNoTracks;
  Details := TrackCountText(TrackList.Items.Count);
  if FBrowseAlbums then
  begin
    Album := AlbumInfo(FAlbum);
    TrackHeading.Caption := Album.Title;
    TrackCount.Caption := Format(rsAlbumTrackCount, [Album.Artist, Details]);
  end
  else
  begin
    TrackHeading.Caption := TracksTab.Caption;
    TrackCount.Caption := Details;
  end;
  TrackList.AccessibleName := TrackHeading.Caption;
  UpdateTrackActions;
end;

function TMusicForm.SelectedTrack: Integer;
var
  Selected: Integer;
begin
  Selected := TrackList.ItemIndex;
  if (Selected < 0) or (Selected >= TrackList.Items.Count) then Exit(-1);
  Result := PtrInt(TrackList.Items[Selected].Data);
end;

procedure TMusicForm.TrackSelectionChanged(Sender: TObject; AIndex: Integer; ASelected: Boolean);
begin
  if FReady then UpdateTrackActions;
end;

procedure TMusicForm.UpdateTrackActions;
begin
  QueueAlbumButton.Enabled := FAlbumTrackCount[FAlbum] > 0;
  AddTrackButton.Enabled := SelectedTrack >= 0;
  PlayTrackButton.Enabled := AddTrackButton.Enabled;
end;

procedure TMusicForm.TrackActivate(Sender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < TrackList.Items.Count) then
    PlayLibraryTrack(PtrInt(TrackList.Items[AIndex].Data));
end;

procedure TMusicForm.PlaySelectedTrack(Sender: TObject);
begin
  PlayLibraryTrack(SelectedTrack);
end;

function TMusicForm.IsQueueIndex(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < Length(FQueue));
end;

procedure TMusicForm.AppendToQueue(ATrack: Integer);
begin
  SetLength(FQueue, Length(FQueue) + 1);
  FQueue[High(FQueue)] := ATrack;
end;

procedure TMusicForm.AppendLibraryTracks(const AAlbum: TAlbumId);
var
  I: Integer;
begin
  for I := 0 to High(FTracks) do
    if FTracks[I].Album = Ord(AAlbum) then AppendToQueue(I);
end;

procedure TMusicForm.QueueAlbum(Sender: TObject);
var
  Added, PreviousCount: Integer;
begin
  PreviousCount := Length(FQueue);
  AppendLibraryTracks(FAlbum);
  Added := Length(FQueue) - PreviousCount;
  if Added = 0 then Exit;
  if not IsQueueIndex(FQueuePosition) then ChangeQueuePosition(PreviousCount, False)
  else RefreshQueue(PreviousCount);
  LibraryStatus.Caption := Format(rsAddedToQueue, [TrackCountText(Added)]);
end;

procedure TMusicForm.QueueTrack(Sender: TObject);
var
  Track: Integer;
begin
  Track := SelectedTrack;
  if Track < 0 then Exit;
  AppendToQueue(Track);
  if not IsQueueIndex(FQueuePosition) then ChangeQueuePosition(High(FQueue), False)
  else RefreshQueue(High(FQueue));
  LibraryStatus.Caption := Format(rsAddedToQueue, [rsSingleTrack]);
end;

procedure TMusicForm.RefreshQueue(ASelection: Integer);
var
  I: Integer;
  Item: TTyListItem;
  Track: TTrack;
begin
  QueueList.Items.BeginUpdate;
  try
    QueueList.Items.Clear;
    for I := 0 to High(FQueue) do
    begin
      Track := FTracks[FQueue[I]];
      Item := QueueList.Items.Add;
      if I = FQueuePosition then Item.Caption := ActiveMarker + Track.Title
      else Item.Caption := Track.Title;
      Item.SubItems.Add(Track.Artist);
      Item.ImageName := TrackCover(Track);
    end;
  finally
    QueueList.Items.EndUpdate;
  end;
  QueueList.ItemIndex := ASelection;
  if IsQueueIndex(ASelection) then QueueList.ScrollIntoView(ASelection);
  QueueList.Visible := Length(FQueue) > 0;
  EmptyQueue.Visible := not QueueList.Visible;
  QueueCount.Caption := TrackCountText(Length(FQueue));
  UpdateQueueActions;
end;

procedure TMusicForm.QueueSelectionChanged(Sender: TObject; AIndex: Integer; ASelected: Boolean);
begin
  if FReady then UpdateQueueActions;
end;

procedure TMusicForm.UpdateQueueActions;
var
  Selected: Integer;
begin
  Selected := QueueList.ItemIndex;
  QueueRemove.Enabled := IsQueueIndex(Selected);
  QueueUp.Enabled := QueueRemove.Enabled and (Selected > 0);
  QueueDown.Enabled := QueueRemove.Enabled and (Selected < High(FQueue));
end;

procedure TMusicForm.QueueKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_DELETE) and (Shift = []) then
  begin
    RemoveQueueItem(Sender);
    Key := 0;
  end;
end;

procedure TMusicForm.QueueActivate(Sender: TObject; AIndex: Integer);
begin
  if IsQueueIndex(AIndex) then ChangeQueuePosition(AIndex, True);
end;

procedure TMusicForm.MoveQueueItem(Sender: TObject);
var
  Selected, Target, Track: Integer;
begin
  Selected := QueueList.ItemIndex;
  Target := Selected + TControl(Sender).Tag;
  if not IsQueueIndex(Selected) or not IsQueueIndex(Target) then Exit;
  Track := FQueue[Selected];
  FQueue[Selected] := FQueue[Target];
  FQueue[Target] := Track;
  if FQueuePosition = Selected then FQueuePosition := Target
  else if FQueuePosition = Target then FQueuePosition := Selected;
  RefreshQueue(Target);
  RefreshPlayback;
end;

procedure TMusicForm.RemoveQueueItem(Sender: TObject);
var
  Selected, I: Integer;
begin
  Selected := QueueList.ItemIndex;
  if not IsQueueIndex(Selected) then Exit;
  for I := Selected to High(FQueue) - 1 do FQueue[I] := FQueue[I + 1];
  SetLength(FQueue, Length(FQueue) - 1);
  if FQueuePosition = Selected then
  begin
    FQueuePosition := -1;
    ChangeQueuePosition(Min(Selected, High(FQueue)), FPlayer.Playing);
  end
  else
  begin
    if FQueuePosition > Selected then Dec(FQueuePosition);
    RefreshQueue(Min(Selected, High(FQueue)));
    RefreshPlayback;
  end;
end;

procedure TMusicForm.ChangeQueuePosition(AIndex: Integer; APlay: Boolean);
begin
  FSeekPending := False;
  LibraryStatus.Caption := '';
  if not IsQueueIndex(AIndex) then
  begin
    FQueuePosition := -1;
    FPlayer.Clear;
  end
  else
  begin
    if (FQueuePosition <> AIndex) or not FPlayer.Loaded then
    begin
      FQueuePosition := AIndex;
      if not FPlayer.Load(FTracks[FQueue[AIndex]].FileName) then
        LibraryStatus.Caption := rsFileUnavailable;
    end;
    if APlay and FPlayer.Loaded and not FPlayer.Play then AudioError;
  end;
  RefreshQueue(FQueuePosition);
  RefreshPlayback;
end;

procedure TMusicForm.PlayLibraryTrack(ATrack: Integer);
var
  I: Integer;
begin
  if ATrack < 0 then Exit;
  if IsQueueIndex(FQueuePosition) and (FQueue[FQueuePosition] = ATrack) then
  begin
    ChangeQueuePosition(FQueuePosition, True);
    Exit;
  end;
  for I := 0 to High(FQueue) do
    if FQueue[I] = ATrack then
    begin
      ChangeQueuePosition(I, True);
      Exit;
    end;
  AppendToQueue(ATrack);
  ChangeQueuePosition(High(FQueue), True);
end;

procedure TMusicForm.TogglePlayback(Sender: TObject);
begin
  if not IsQueueIndex(FQueuePosition) then Exit;
  if not FPlayer.Loaded then
  begin
    ChangeQueuePosition(FQueuePosition, True);
    Exit;
  end;
  if FSeekPending then CommitSeek;
  LibraryStatus.Caption := '';
  if FPlayer.Playing then
  begin
    if not FPlayer.Pause then AudioError;
  end
  else if not FPlayer.Play then AudioError;
  RefreshPlayback;
end;

procedure TMusicForm.PreviousTrack(Sender: TObject);
begin
  if IsQueueIndex(FQueuePosition - 1) then
    ChangeQueuePosition(FQueuePosition - 1, FPlayer.Playing);
end;

procedure TMusicForm.NextTrack(Sender: TObject);
begin
  if IsQueueIndex(FQueuePosition + 1) then
    ChangeQueuePosition(FQueuePosition + 1, FPlayer.Playing);
end;

procedure TMusicForm.VolumeChanged(Sender: TObject);
begin
  if not FReady then Exit;
  FPlayer.Volume := VolumeBar.Position;
  VolumeBar.SelEnd := FPlayer.Volume;
  VolumeValue.Caption := IntToStr(FPlayer.Volume) + '%';
  if FPlayer.Volume = 0 then
  begin
    VolumeButton.GlyphName := 'volume-x';
    SetButtonHint(VolumeButton, rsUnmute);
  end
  else
  begin
    FLastVolume := FPlayer.Volume;
    if FPlayer.Volume < 45 then VolumeButton.GlyphName := 'volume-1'
    else VolumeButton.GlyphName := 'volume-2';
    SetButtonHint(VolumeButton, rsMute);
  end;
end;

procedure TMusicForm.ToggleMute(Sender: TObject);
begin
  if FPlayer.Volume = 0 then VolumeBar.Position := Max(1, FLastVolume)
  else VolumeBar.Position := 0;
end;

procedure TMusicForm.SeekChanged(Sender: TObject);
begin
  if not FReady or FUpdatingTime or not FPlayer.Loaded then Exit;
  FSeekPending := True;
  FSeekChangedAt := GetTickCount64;
  ElapsedTime.Caption := TimeText(SeekBar.Position);
  SeekBar.SelEnd := SeekBar.Position;
  PlaybackTimer.Enabled := True;
end;

procedure TMusicForm.CommitSeek;
begin
  FSeekPending := False;
  if not FPlayer.Seek(SeekBar.Position) then AudioError;
end;

procedure TMusicForm.PlaybackTick(Sender: TObject);
begin
  if FSeekPending and (GetTickCount64 - FSeekChangedAt >= 100) then CommitSeek;
  if not FPlayer.Poll then
  begin
    AudioError;
    RefreshPlayback;
  end
  else if FPlayer.Finished then
  begin
    if IsQueueIndex(FQueuePosition + 1) then ChangeQueuePosition(FQueuePosition + 1, True)
    else RefreshPlayback;
  end
  else
  begin
    RefreshTime;
    PlaybackTimer.Enabled := FPlayer.Playing or FSeekPending;
  end;
end;

procedure TMusicForm.RefreshPlayback;
var
  Track: TTrack;
begin
  if IsQueueIndex(FQueuePosition) then
  begin
    Track := FTracks[FQueue[FQueuePosition]];
    NowTitle.Caption := Track.Title;
    NowArtist.Caption := Track.Artist;
    NowCover.ImageName := TrackCover(Track);
    NowCover.Visible := NowCover.ImageName <> 'disc-3';
  end
  else
  begin
    NowTitle.Caption := rsNothingQueued;
    NowArtist.Caption := '';
    NowCover.Visible := False;
  end;
  CoverPlaceholder.Visible := not NowCover.Visible;
  PlayButton.Enabled := IsQueueIndex(FQueuePosition);
  PreviousButton.Enabled := IsQueueIndex(FQueuePosition - 1);
  NextButton.Enabled := IsQueueIndex(FQueuePosition + 1);
  SeekBar.Enabled := FPlayer.Loaded;
  if FPlayer.Playing then
  begin
    PlayButton.GlyphName := 'pause';
    SetButtonHint(PlayButton, rsPause);
  end
  else
  begin
    PlayButton.GlyphName := 'play';
    SetButtonHint(PlayButton, rsPlay);
  end;
  RefreshTime;
  PlaybackTimer.Enabled := FPlayer.Playing or FSeekPending;
end;

procedure TMusicForm.RefreshTime;
begin
  if FSeekPending then Exit;
  FUpdatingTime := True;
  try
    ElapsedTime.Caption := TimeText(FPlayer.Position);
    TotalTime.Caption := TimeText(FPlayer.Duration);
    SeekBar.Max := Max(1, FPlayer.Duration);
    SeekBar.Position := FPlayer.Position;
    SeekBar.SelEnd := SeekBar.Position;
  finally
    FUpdatingTime := False;
  end;
end;

procedure TMusicForm.AudioError;
begin
  {$IFDEF WINDOWS}
  LibraryStatus.Caption := rsAudioUnavailable;
  {$ELSE}
  LibraryStatus.Caption := rsPlatformUnavailable;
  {$ENDIF}
end;

end.
