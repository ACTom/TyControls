unit test.print.fakeprinter;

{$mode objfpc}{$H+}

{ A printer the print dialogs' tests can rely on: the same three devices on every machine, with
  papers, trays, an orientation and an unprintable border each, so a test asks what the dialogs
  do with a printer and not what this machine has installed. It is an LCL TPrinter like the
  real ones (TWinPrinter, TCUPSPrinter), answering through the same Do* methods, and it keeps
  each device's settings apart the way the real ones keep each printer's DEVMODE.

  UseFakePrinter puts it in place of Printers.Printer, which is what the dialogs read;
  PutBackPrinter puts the real one back. A test that swaps must put back in a finally: the
  real printer is freed by the LCL at the end, and the fake would be freed in its place.

  REGISTERS NO TESTS. }

interface

uses
  Classes, SysUtils, Types, Printers;

type
  TFakePaper = record
    Name: string;
    W, H: Integer;   // portrait, in device pixels at the printer's DPI
  end;

  TFakeDevice = class
  public
    Name: string;
    Papers: array of TFakePaper;
    Bins: TStringList;
    Paper, Bin: string;
    Orientation: TPrinterOrientation;
    Copies: Integer;
    State: TPrinterState;
    Network, Rejecting: Boolean;
    { What the device cannot print on, on its current paper, portrait: left, top, right, bottom. }
    Unprintable: TRect;
    constructor Create;
    destructor Destroy; override;
    function PaperIndex(const AName: string): Integer;
    procedure AddPaper(const AName: string; AW, AH: Integer);
  end;

  TFakePrinter = class(TPrinter)
  private
    FDevices: TList;
    FCur: Integer;
    function Dev: TFakeDevice;
  protected
    procedure DoEnumPrinters(Lst: TStrings); override;
    function DoSetPrinter(aName: string): Integer; override;
    procedure DoEnumPapers(Lst: TStrings); override;
    function DoGetPaperName: string; override;
    function DoGetDefaultPaperName: string; override;
    procedure DoSetPaperName(aName: string); override;
    function DoGetPaperRect(aName: string; var aPaperRc: TPaperRect): Integer; override;
    procedure DoEnumBins(Lst: TStrings); override;
    function DoGetBinName: string; override;
    function DoGetDefaultBinName: string; override;
    procedure DoSetBinName(aName: string); override;
    function DoGetCopies: Integer; override;
    procedure DoSetCopies(aValue: Integer); override;
    function DoGetOrientation: TPrinterOrientation; override;
    procedure DoSetOrientation(aValue: TPrinterOrientation); override;
    function DoGetPrinterState: TPrinterState; override;
    function GetPrinterType: TPrinterType; override;
    function GetCanPrint: Boolean; override;
    function GetXDPI: Integer; override;
    function GetYDPI: Integer; override;
  public
    constructor Create; override;
    destructor Destroy; override;
    function AddDevice(const AName: string): TFakeDevice;
    function Device(AIndex: Integer): TFakeDevice;
    function DeviceCount: Integer;
  end;

const
  CFakeDpi = 600;

{ Three devices:
    0 'Alpha Laser'  A4, Letter, A5; trays Tray 1, Tray 2, Manual feed; on A4, Tray 1, portrait;
                     ready, local; cannot print 100 / 120 / 100 / 140 px round A4
    1 'Beta Inkjet'  Letter, Legal; no trays; on Letter, landscape; stopped, network
    2 'Gamma PDF'    A4, A5; tray Auto; on A5, portrait; ready, local, does not accept jobs
  Alpha is selected. }
function NewStandardFakePrinter: TFakePrinter;
{ A printer implementation with no printer installed. }
function NewEmptyFakePrinter: TFakePrinter;

procedure UseFakePrinter(AFake: TPrinter);
procedure PutBackPrinter;

implementation

var
  GSaved: TPrinter = nil;
  GSwapped: Boolean = False;

{ TFakeDevice }

constructor TFakeDevice.Create;
begin
  inherited Create;
  Bins := TStringList.Create;
  Copies := 1;
  State := psReady;
  Orientation := poPortrait;
end;

destructor TFakeDevice.Destroy;
begin
  Bins.Free;
  inherited Destroy;
end;

function TFakeDevice.PaperIndex(const AName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Papers) do
    if Papers[i].Name = AName then Exit(i);
  Result := -1;
end;

procedure TFakeDevice.AddPaper(const AName: string; AW, AH: Integer);
begin
  SetLength(Papers, Length(Papers) + 1);
  Papers[High(Papers)].Name := AName;
  Papers[High(Papers)].W := AW;
  Papers[High(Papers)].H := AH;
end;

{ TFakePrinter }

constructor TFakePrinter.Create;
begin
  inherited Create;
  FDevices := TList.Create;
  FCur := -1;
end;

destructor TFakePrinter.Destroy;
var
  i: Integer;
begin
  inherited Destroy;   // DoDestroy still asks the printer list
  for i := 0 to FDevices.Count - 1 do TFakeDevice(FDevices[i]).Free;
  FDevices.Free;
end;

function TFakePrinter.AddDevice(const AName: string): TFakeDevice;
begin
  Result := TFakeDevice.Create;
  Result.Name := AName;
  FDevices.Add(Result);
end;

function TFakePrinter.Device(AIndex: Integer): TFakeDevice;
begin
  Result := TFakeDevice(FDevices[AIndex]);
end;

function TFakePrinter.DeviceCount: Integer;
begin
  Result := FDevices.Count;
end;

function TFakePrinter.Dev: TFakeDevice;
begin
  if (FCur < 0) or (FCur >= FDevices.Count) then Result := nil
  else Result := TFakeDevice(FDevices[FCur]);
end;

procedure TFakePrinter.DoEnumPrinters(Lst: TStrings);
var
  i: Integer;
begin
  for i := 0 to FDevices.Count - 1 do Lst.Add(TFakeDevice(FDevices[i]).Name);
end;

function TFakePrinter.DoSetPrinter(aName: string): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to FDevices.Count - 1 do
    if TFakeDevice(FDevices[i]).Name = aName then
    begin
      FCur := i;
      Exit(i);
    end;
end;

procedure TFakePrinter.DoEnumPapers(Lst: TStrings);
var
  i: Integer;
begin
  if Dev = nil then Exit;
  for i := 0 to High(Dev.Papers) do Lst.Add(Dev.Papers[i].Name);
end;

function TFakePrinter.DoGetPaperName: string;
begin
  if Dev = nil then Result := '' else Result := Dev.Paper;
end;

function TFakePrinter.DoGetDefaultPaperName: string;
begin
  if (Dev = nil) or (Length(Dev.Papers) = 0) then Result := '' else Result := Dev.Papers[0].Name;
end;

procedure TFakePrinter.DoSetPaperName(aName: string);
begin
  if Dev <> nil then Dev.Paper := aName;
end;

function TFakePrinter.DoGetPaperRect(aName: string; var aPaperRc: TPaperRect): Integer;
var
  i: Integer;
  w, h: Integer;
  u: TRect;
begin
  Result := -1;
  if Dev = nil then Exit;
  i := Dev.PaperIndex(aName);
  if i < 0 then Exit;
  w := Dev.Papers[i].W;
  h := Dev.Papers[i].H;
  if aName <> Dev.Paper then
  begin
    { As TWinPrinter: another paper's physical size only, portrait. }
    aPaperRc.PhysicalRect := Rect(0, 0, w, h);
    aPaperRc.WorkRect := aPaperRc.PhysicalRect;
    Exit(1);
  end;
  u := Dev.Unprintable;
  if Dev.Orientation in [poLandscape, poReverseLandscape] then
  begin
    aPaperRc.PhysicalRect := Rect(0, 0, h, w);
    { The page turned: what was the top edge is now the left (TyTurnMargins' way round). }
    u := Rect(Dev.Unprintable.Top, Dev.Unprintable.Right, Dev.Unprintable.Bottom, Dev.Unprintable.Left);
  end
  else
    aPaperRc.PhysicalRect := Rect(0, 0, w, h);
  aPaperRc.WorkRect := Rect(u.Left, u.Top, aPaperRc.PhysicalRect.Right - u.Right,
    aPaperRc.PhysicalRect.Bottom - u.Bottom);
  Result := 1;
end;

procedure TFakePrinter.DoEnumBins(Lst: TStrings);
begin
  Lst.Clear;
  if Dev <> nil then Lst.Assign(Dev.Bins);
end;

function TFakePrinter.DoGetBinName: string;
begin
  if Dev = nil then Result := '' else Result := Dev.Bin;
end;

function TFakePrinter.DoGetDefaultBinName: string;
begin
  if (Dev = nil) or (Dev.Bins.Count = 0) then Result := '' else Result := Dev.Bins[0];
end;

procedure TFakePrinter.DoSetBinName(aName: string);
begin
  if Dev <> nil then Dev.Bin := aName;
end;

function TFakePrinter.DoGetCopies: Integer;
begin
  if Dev = nil then Result := 1 else Result := Dev.Copies;
end;

procedure TFakePrinter.DoSetCopies(aValue: Integer);
begin
  if Dev <> nil then Dev.Copies := aValue;
end;

function TFakePrinter.DoGetOrientation: TPrinterOrientation;
begin
  if Dev = nil then Result := poPortrait else Result := Dev.Orientation;
end;

procedure TFakePrinter.DoSetOrientation(aValue: TPrinterOrientation);
begin
  if Dev <> nil then Dev.Orientation := aValue;
end;

function TFakePrinter.DoGetPrinterState: TPrinterState;
begin
  if Dev = nil then Result := psNoDefine else Result := Dev.State;
end;

function TFakePrinter.GetPrinterType: TPrinterType;
begin
  if (Dev <> nil) and Dev.Network then Result := ptNetWork else Result := ptLocal;
end;

function TFakePrinter.GetCanPrint: Boolean;
begin
  Result := (Dev <> nil) and not Dev.Rejecting;
end;

function TFakePrinter.GetXDPI: Integer;
begin
  Result := CFakeDpi;
end;

function TFakePrinter.GetYDPI: Integer;
begin
  Result := CFakeDpi;
end;

function NewStandardFakePrinter: TFakePrinter;
var
  d: TFakeDevice;
begin
  Result := TFakePrinter.Create;
  d := Result.AddDevice('Alpha Laser');
  d.AddPaper('A4', 4961, 7016);
  d.AddPaper('Letter', 5100, 6600);
  d.AddPaper('A5', 3496, 4961);
  d.Bins.Add('Tray 1');
  d.Bins.Add('Tray 2');
  d.Bins.Add('Manual feed');
  d.Paper := 'A4';
  d.Bin := 'Tray 1';
  d.Unprintable := Rect(100, 120, 100, 140);

  d := Result.AddDevice('Beta Inkjet');
  d.AddPaper('Letter', 5100, 6600);
  d.AddPaper('Legal', 5100, 8400);
  d.Paper := 'Letter';
  d.Orientation := poLandscape;
  d.State := psStopped;
  d.Network := True;
  d.Unprintable := Rect(60, 60, 60, 60);

  d := Result.AddDevice('Gamma PDF');
  d.AddPaper('A4', 4961, 7016);
  d.AddPaper('A5', 3496, 4961);
  d.Bins.Add('Auto');
  d.Paper := 'A5';
  d.Bin := 'Auto';
  d.Rejecting := True;

  Result.PrinterIndex := 0;
end;

function NewEmptyFakePrinter: TFakePrinter;
begin
  Result := TFakePrinter.Create;
end;

procedure UseFakePrinter(AFake: TPrinter);
begin
  if not GSwapped then
  begin
    GSaved := Printers.Printer;
    GSwapped := True;
  end;
  Printers.Printer := AFake;
end;

procedure PutBackPrinter;
begin
  if not GSwapped then Exit;
  Printers.Printer := GSaved;
  GSaved := nil;
  GSwapped := False;
end;

end.
