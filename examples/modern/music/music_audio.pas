unit music_audio;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils
  {$IFDEF WINDOWS}, Windows, MMSystem{$ENDIF};

type
  TWaveInfo = record
    FormatTag, Channels, SampleRate, BitsPerSample, BlockAlign: Integer;
    DataOffset, FrameCount: Int64;
  end;

  {$IFDEF WINDOWS}
  TWaveBuffer = record
    Header: TWaveHdr;
    Samples: array of SmallInt;
    Prepared, Queued: Boolean;
  end;
  {$ENDIF}

  TMusicPlayer = class
  private
    FStream: TStream;
    FInfo: TWaveInfo;
    FFrame: Int64;
    FPlaying, FFinished: Boolean;
    FVolume: Integer;
    {$IFDEF WINDOWS}
    FDevice: HWAVEOUT;
    FBuffers: array[0..3] of TWaveBuffer;
    FInput: TBytes;
    FBaseFrame, FNextFrame: Int64;
    FNextBuffer: Integer;
    procedure CloseDevice;
    procedure ReadDevicePosition;
    function FillQueue: Boolean;
    function StartDevice: Boolean;
    {$ENDIF}
    function GetDuration: Integer;
    function GetLoaded: Boolean;
    function GetPosition: Integer;
    procedure SetVolume(AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    function Load(const AFileName: string): Boolean;
    procedure Clear;
    function Play: Boolean;
    function Pause: Boolean;
    function Seek(AMilliseconds: Integer): Boolean;
    function Poll: Boolean;
    property Duration: Integer read GetDuration;
    property Position: Integer read GetPosition;
    property Playing: Boolean read FPlaying;
    property Finished: Boolean read FFinished;
    property Loaded: Boolean read GetLoaded;
    property Volume: Integer read FVolume write SetVolume;
  end;

function ReadWaveDuration(const AFileName: string; out AMilliseconds: Integer): Boolean;

implementation

uses Math, LazFileUtils;

const
  Pcm = 1;
  FloatPcm = 3;
  Extensible = $FFFE;
  PcmGuid: TGuid = '{00000001-0000-0010-8000-00AA00389B71}';
  FloatGuid: TGuid = '{00000003-0000-0010-8000-00AA00389B71}';

type
  TWaveFileStream = class(THandleStream)
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
  end;

  TFourCC = array[0..3] of AnsiChar;
  TChunkHeader = packed record
    ID: TFourCC;
    Length: Cardinal;
  end;
  TWaveFormat = packed record
    Tag, Channels: Word;
    SampleRate, BytesPerSecond: Cardinal;
    BlockAlign, BitsPerSample: Word;
  end;
  TWaveFormatExtension = packed record
    Size, ValidBits: Word;
    ChannelMask: Cardinal;
    SubFormat: TGuid;
  end;

constructor TWaveFileStream.Create(const AFileName: string);
begin
  inherited Create(FileOpenUTF8(AFileName, fmOpenRead or fmShareDenyWrite));
  if Handle = THandle(-1) then
    raise EFOpenError.Create(AFileName);
end;

destructor TWaveFileStream.Destroy;
begin
  if Handle <> THandle(-1) then FileClose(Handle);
  inherited Destroy;
end;

function ReadWaveInfo(AStream: TStream; out AInfo: TWaveInfo): Boolean;
var
  Chunk: TChunkHeader;
  Kind: TFourCC;
  Fmt: TWaveFormat;
  Extra: TWaveFormatExtension;
  RiffEnd, ChunkEnd, ChunkLength, DataLength: Int64;
begin
  Result := False;
  AInfo := Default(TWaveInfo);
  AStream.ReadBuffer(Chunk, SizeOf(Chunk));
  AStream.ReadBuffer(Kind, SizeOf(Kind));
  if (Chunk.ID <> 'RIFF') or (Kind <> 'WAVE') then Exit;
  RiffEnd := Int64(LEtoN(Chunk.Length)) + 8;
  if (RiffEnd > AStream.Size) or (RiffEnd < AStream.Position) then Exit;
  DataLength := 0;
  while AStream.Position + SizeOf(Chunk) <= RiffEnd do
  begin
    AStream.ReadBuffer(Chunk, SizeOf(Chunk));
    ChunkLength := LEtoN(Chunk.Length);
    ChunkEnd := AStream.Position + ChunkLength;
    if ChunkEnd > RiffEnd then Exit;
    if (Chunk.ID = 'fmt ') and (AInfo.FormatTag = 0) then
    begin
      if ChunkLength < SizeOf(Fmt) then Exit;
      AStream.ReadBuffer(Fmt, SizeOf(Fmt));
      AInfo.FormatTag := LEtoN(Fmt.Tag);
      AInfo.Channels := LEtoN(Fmt.Channels);
      AInfo.SampleRate := LEtoN(Fmt.SampleRate);
      AInfo.BitsPerSample := LEtoN(Fmt.BitsPerSample);
      AInfo.BlockAlign := LEtoN(Fmt.BlockAlign);
      if AInfo.FormatTag = Extensible then
      begin
        if ChunkLength < SizeOf(Fmt) + SizeOf(Extra) then Exit;
        AStream.ReadBuffer(Extra, SizeOf(Extra));
        if LEtoN(Extra.Size) < 22 then Exit;
        if IsEqualGUID(Extra.SubFormat, PcmGuid) then AInfo.FormatTag := Pcm
        else if IsEqualGUID(Extra.SubFormat, FloatGuid) then AInfo.FormatTag := FloatPcm;
      end;
    end
    else if (Chunk.ID = 'data') and (AInfo.DataOffset = 0) then
    begin
      AInfo.DataOffset := AStream.Position;
      DataLength := ChunkLength;
    end;
    if (AInfo.FormatTag <> 0) and (AInfo.DataOffset > 0) then Break;
    AStream.Position := ChunkEnd + (ChunkLength mod 2);
  end;

  if not (AInfo.Channels in [1, 2]) or (AInfo.SampleRate < 8000) or
    (AInfo.SampleRate > 192000) then Exit;
  case AInfo.FormatTag of
    Pcm: if not (AInfo.BitsPerSample in [8, 16, 24, 32]) then Exit;
    FloatPcm: if AInfo.BitsPerSample <> 32 then Exit;
    else Exit;
  end;
  if AInfo.BlockAlign <> AInfo.Channels * (AInfo.BitsPerSample div 8) then Exit;
  if DataLength mod AInfo.BlockAlign <> 0 then Exit;
  AInfo.FrameCount := DataLength div AInfo.BlockAlign;
  Result := AInfo.FrameCount > 0;
end;

function OpenWave(const AFileName: string; out AInfo: TWaveInfo): TStream;
begin
  Result := nil;
  try
    Result := TWaveFileStream.Create(AFileName);
    if not ReadWaveInfo(Result, AInfo) then FreeAndNil(Result);
  except
    on E: EStreamError do FreeAndNil(Result);
  end;
end;

function ReadWaveDuration(const AFileName: string; out AMilliseconds: Integer): Boolean;
var
  Info: TWaveInfo;
  Stream: TStream;
begin
  AMilliseconds := 0;
  Stream := OpenWave(AFileName, Info);
  Result := Assigned(Stream);
  if Result then
  begin
    AMilliseconds := Max(1, (Info.FrameCount * 1000 + Info.SampleRate - 1) div Info.SampleRate);
    Stream.Free;
  end;
end;

constructor TMusicPlayer.Create;
begin
  inherited Create;
  FVolume := 65;
end;

destructor TMusicPlayer.Destroy;
begin
  Clear;
  inherited Destroy;
end;

function TMusicPlayer.Load(const AFileName: string): Boolean;
begin
  Clear;
  FStream := OpenWave(AFileName, FInfo);
  Result := Loaded;
end;

procedure TMusicPlayer.Clear;
begin
  {$IFDEF WINDOWS}CloseDevice;{$ENDIF}
  FreeAndNil(FStream);
  FInfo := Default(TWaveInfo);
  FFrame := 0;
  FPlaying := False;
  FFinished := False;
end;

function TMusicPlayer.GetDuration: Integer;
begin
  Result := 0;
  if Loaded then
    Result := (FInfo.FrameCount * 1000 + FInfo.SampleRate - 1) div FInfo.SampleRate;
end;

function TMusicPlayer.GetLoaded: Boolean;
begin
  Result := Assigned(FStream);
end;

function TMusicPlayer.GetPosition: Integer;
begin
  Result := 0;
  if Loaded then
    if FFrame = FInfo.FrameCount then Result := Duration
    else Result := FFrame * 1000 div FInfo.SampleRate;
end;

procedure TMusicPlayer.SetVolume(AValue: Integer);
begin
  FVolume := EnsureRange(AValue, 0, 100);
end;

function TMusicPlayer.Play: Boolean;
begin
  Result := False;
  if not Loaded then Exit;
  {$IFDEF WINDOWS}
  if FPlaying then Exit(True);
  if FFrame >= FInfo.FrameCount then FFrame := 0;
  FFinished := False;
  if FDevice = 0 then
    Result := StartDevice
  else
    Result := waveOutRestart(FDevice) = MMSYSERR_NOERROR;
  if not Result then CloseDevice;
  FPlaying := Result;
  {$ENDIF}
end;

function TMusicPlayer.Pause: Boolean;
begin
  Result := True;
  {$IFDEF WINDOWS}
  if FPlaying then
  begin
    Result := waveOutPause(FDevice) = MMSYSERR_NOERROR;
    if Result then ReadDevicePosition
    else CloseDevice;
    FPlaying := False;
  end;
  {$ENDIF}
end;

function TMusicPlayer.Seek(AMilliseconds: Integer): Boolean;
{$IFDEF WINDOWS}
var
  WasPlaying: Boolean;
{$ENDIF}
begin
  if not Loaded then Exit(False);
  {$IFDEF WINDOWS}
  WasPlaying := FPlaying;
  CloseDevice;
  {$ENDIF}
  FFrame := EnsureRange(Int64(AMilliseconds) * FInfo.SampleRate div 1000,
    Int64(0), FInfo.FrameCount);
  FFinished := False;
  Result := True;
  {$IFDEF WINDOWS}
  if WasPlaying then
    if FFrame < FInfo.FrameCount then Result := Play
    else FFinished := True;
  {$ENDIF}
end;

function TMusicPlayer.Poll: Boolean;
{$IFDEF WINDOWS}
var
  I: Integer;
{$ENDIF}
begin
  Result := True;
  {$IFDEF WINDOWS}
  if not FPlaying then Exit;
  ReadDevicePosition;
  Result := FillQueue;
  if not Result then
  begin
    CloseDevice;
    Exit;
  end;
  if FNextFrame < FInfo.FrameCount then Exit;
  for I := Low(FBuffers) to High(FBuffers) do
    if FBuffers[I].Queued and ((FBuffers[I].Header.dwFlags and WHDR_DONE) = 0) then Exit;
  CloseDevice;
  FFrame := FInfo.FrameCount;
  FFinished := True;
  {$ENDIF}
end;

{$IFDEF WINDOWS}

procedure TMusicPlayer.ReadDevicePosition;
var
  Time: TMMTime;
  Offset: Int64;
begin
  Time := Default(TMMTime);
  Time.wType := TIME_SAMPLES;
  if waveOutGetPosition(FDevice, @Time, SizeOf(Time)) <> MMSYSERR_NOERROR then Exit;
  case Time.wType of
    TIME_SAMPLES: Offset := Time.sample;
    TIME_BYTES: Offset := Time.cb div (FInfo.Channels * SizeOf(SmallInt));
    TIME_MS: Offset := Int64(Time.ms) * FInfo.SampleRate div 1000;
    else Exit;
  end;
  FFrame := EnsureRange(FBaseFrame + Offset, FFrame, FNextFrame);
end;

procedure TMusicPlayer.CloseDevice;
var
  I: Integer;
begin
  FPlaying := False;
  if FDevice = 0 then Exit;
  waveOutReset(FDevice);
  for I := Low(FBuffers) to High(FBuffers) do
  begin
    if FBuffers[I].Prepared then
      waveOutUnprepareHeader(FDevice, @FBuffers[I].Header, SizeOf(TWaveHdr));
    FBuffers[I] := Default(TWaveBuffer);
  end;
  waveOutClose(FDevice);
  FDevice := 0;
end;

function TMusicPlayer.StartDevice: Boolean;
var
  Format: TWaveFormatEx;
  BufferSamples, I: Integer;
begin
  Result := False;
  Format := Default(TWaveFormatEx);
  Format.wFormatTag := WAVE_FORMAT_PCM;
  Format.nChannels := FInfo.Channels;
  Format.nSamplesPerSec := FInfo.SampleRate;
  Format.wBitsPerSample := 16;
  Format.nBlockAlign := FInfo.Channels * SizeOf(SmallInt);
  Format.nAvgBytesPerSec := Format.nSamplesPerSec * Format.nBlockAlign;
  if waveOutOpen(@FDevice, WAVE_MAPPER, @Format, 0, 0, CALLBACK_NULL) <> MMSYSERR_NOERROR then
  begin
    FDevice := 0;
    Exit;
  end;
  { Four 64 ms buffers leave the GUI time to paint between refills. }
  BufferSamples := (FInfo.SampleRate * 64 div 1000) * FInfo.Channels;
  SetLength(FInput, BufferSamples * (FInfo.BitsPerSample div 8));
  for I := Low(FBuffers) to High(FBuffers) do
  begin
    SetLength(FBuffers[I].Samples, BufferSamples);
    FBuffers[I].Header.lpData := PChar(@FBuffers[I].Samples[0]);
    FBuffers[I].Header.dwBufferLength := BufferSamples * SizeOf(SmallInt);
    if waveOutPrepareHeader(FDevice, @FBuffers[I].Header, SizeOf(TWaveHdr)) <> MMSYSERR_NOERROR then Exit;
    FBuffers[I].Prepared := True;
  end;
  FBaseFrame := FFrame;
  FNextFrame := FFrame;
  FNextBuffer := 0;
  FStream.Position := FInfo.DataOffset + FFrame * FInfo.BlockAlign;
  Result := FillQueue;
end;

function DecodeSample(AInput: PByte; AWidth: Integer; AFloat: Boolean): SmallInt;
var
  Sample: Single;
begin
  if AFloat then
  begin
    Move(AInput^, Sample, SizeOf(Sample));
    if IsNan(Sample) then Exit(0);
    if Sample >= 1 then Exit(High(SmallInt));
    if Sample <= -1 then Exit(Low(SmallInt));
    Exit(Round(Sample * High(SmallInt)));
  end;
  if AWidth = 1 then Exit((Integer(AInput^) - 128) * 256);
  Result := SmallInt(Word(AInput[AWidth - 2]) or (Word(AInput[AWidth - 1]) shl 8));
end;

function TMusicPlayer.FillQueue: Boolean;
var
  Buffer: ^TWaveBuffer;
  Frames, Samples, SampleWidth, Gain, I: Integer;
  Source: PByte;
begin
  Result := True;
  SampleWidth := FInfo.BitsPerSample div 8;
  { Gain is applied to this stream's samples only. Leave device volume alone. }
  Gain := FVolume * FVolume;
  while FNextFrame < FInfo.FrameCount do
  begin
    Buffer := @FBuffers[FNextBuffer];
    if Buffer^.Queued and ((Buffer^.Header.dwFlags and WHDR_DONE) = 0) then Exit;
    Frames := Min(Length(Buffer^.Samples) div FInfo.Channels, FInfo.FrameCount - FNextFrame);
    Samples := Frames * FInfo.Channels;
    if FStream.Read(FInput[0], Samples * SampleWidth) <> Samples * SampleWidth then Exit(False);
    Source := @FInput[0];
    for I := 0 to Samples - 1 do
    begin
      Buffer^.Samples[I] := DecodeSample(Source, SampleWidth, FInfo.FormatTag = FloatPcm) * Gain div 10000;
      Inc(Source, SampleWidth);
    end;
    Buffer^.Header.dwBufferLength := Samples * SizeOf(SmallInt);
    if waveOutWrite(FDevice, @Buffer^.Header, SizeOf(TWaveHdr)) <> MMSYSERR_NOERROR then Exit(False);
    Buffer^.Queued := True;
    Inc(FNextFrame, Frames);
    FNextBuffer := (FNextBuffer + 1) mod Length(FBuffers);
  end;
end;

{$ENDIF}

end.
