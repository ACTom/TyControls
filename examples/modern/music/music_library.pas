unit music_library;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TAlbumId = (aiAfterRain, aiTideglass, aiLastLight);

  TAlbum = record
    Title, Artist, CoverName: string;
  end;

  TTrack = record
    Title, Artist, FileName: string;
    Album, TrackNumber, Duration: Integer;
  end;

  TTracks = array of TTrack;

function MusicDirectory: string;
function AssetFile(const AName: string): string;
function AlbumInfo(AAlbum: TAlbumId): TAlbum;
procedure LoadDemoTracks(out ATracks: TTracks);
function ImportTrack(const AFileName: string; var ATracks: TTracks): Boolean;

implementation

uses SysUtils, LazFileUtils, music_audio;

const
  CoverNames: array[TAlbumId] of string = ('after-rain', 'tideglass', 'last-light');
  TrackFiles: array[0..8] of string = ('soft-signal.wav', 'blue-window.wav',
    'rain-garden.wav', 'soundings.wav', 'tide-table.wav', 'green-hour.wav',
    'westbound.wav', 'amber-plain.wav', 'night-mile.wav');

resourcestring
  rsAfterRain = 'After the Rain';
  rsMorrowField = 'Morrow Field';
  rsTideglass = 'Tideglass';
  rsJuniperCoast = 'Juniper Coast';
  rsLastLight = 'Last Light';
  rsSableRoad = 'Sable Road';
  rsSoftSignal = 'Soft Signal';
  rsBlueWindow = 'Blue Window';
  rsRainGarden = 'Rain Garden';
  rsSoundings = 'Soundings';
  rsTideTable = 'Tide Table';
  rsGreenHour = 'Green Hour';
  rsWestbound = 'Westbound';
  rsAmberPlain = 'Amber Plain';
  rsNightMile = 'Night Mile';
  rsLocalFiles = 'Local files';

function MusicDirectory: string;
var
  Directory, Parent: string;
  Level: Integer;
begin
  Result := ExtractFilePath(ExpandFileNameUTF8(ParamStr(0)));
  Directory := Result;
  for Level := 1 to 8 do
  begin
    if FileExistsUTF8(Directory + 'music.lpi') or
      FileExistsUTF8(Directory + 'languages' + PathDelim + 'music.zh_CN.po') or
      FileExistsUTF8(Directory + 'assets' + PathDelim + TrackFiles[0]) then Exit(Directory);
    Parent := ExtractFilePath(ExcludeTrailingPathDelimiter(Directory));
    if (Parent = '') or (Parent = Directory) then Break;
    Directory := Parent;
  end;
end;

function AssetFile(const AName: string): string;
begin
  Result := MusicDirectory + 'assets' + PathDelim + AName;
end;

function AlbumInfo(AAlbum: TAlbumId): TAlbum;
begin
  case AAlbum of
    aiAfterRain:
      begin
        Result.Title := rsAfterRain;
        Result.Artist := rsMorrowField;
      end;
    aiTideglass:
      begin
        Result.Title := rsTideglass;
        Result.Artist := rsJuniperCoast;
      end;
    aiLastLight:
      begin
        Result.Title := rsLastLight;
        Result.Artist := rsSableRoad;
      end;
  end;
  Result.CoverName := CoverNames[AAlbum];
end;

procedure LoadDemoTracks(out ATracks: TTracks);
var
  Titles: array[0..8] of string;
  Track: TTrack;
  Album: TAlbum;
  I: Integer;
begin
  Titles[0] := rsSoftSignal;
  Titles[1] := rsBlueWindow;
  Titles[2] := rsRainGarden;
  Titles[3] := rsSoundings;
  Titles[4] := rsTideTable;
  Titles[5] := rsGreenHour;
  Titles[6] := rsWestbound;
  Titles[7] := rsAmberPlain;
  Titles[8] := rsNightMile;
  ATracks := nil;
  for I := Low(TrackFiles) to High(TrackFiles) do
  begin
    Track.FileName := AssetFile(TrackFiles[I]);
    if not ReadWaveDuration(Track.FileName, Track.Duration) then Continue;
    Track.Album := I div 3;
    Track.TrackNumber := I mod 3 + 1;
    Album := AlbumInfo(TAlbumId(Track.Album));
    Track.Artist := Album.Artist;
    Track.Title := Titles[I];
    SetLength(ATracks, Length(ATracks) + 1);
    ATracks[High(ATracks)] := Track;
  end;
end;

function ImportTrack(const AFileName: string; var ATracks: TTracks): Boolean;
var
  Track: TTrack;
  I: Integer;
begin
  Track.FileName := ExpandFileNameUTF8(AFileName);
  for I := 0 to High(ATracks) do
    if CompareFilenames(ATracks[I].FileName, Track.FileName) = 0 then Exit(False);
  if not ReadWaveDuration(Track.FileName, Track.Duration) then Exit(False);
  Track.Title := ChangeFileExt(ExtractFileName(Track.FileName), '');
  Track.Artist := rsLocalFiles;
  Track.Album := -1;
  Track.TrackNumber := 0;
  SetLength(ATracks, Length(ATracks) + 1);
  ATracks[High(ATracks)] := Track;
  Result := True;
end;

end.
