unit tyControls.DB.CtrlGrid;
{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, DB, LMessages,
  tyControls.Base, tyControls.Controller, tyControls.ScrollBar;

type
  TTyDBCtrlGridOrientation = (cgoVertical, cgoHorizontal);
  TTyDBCtrlGridBorder = (cgbNone, cgbSingle);
  TTyDBCtrlGridPaintPanelEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    AIndex: Integer; const ARect: TRect; ASelected: Boolean) of object;

  TTyCustomDBCtrlGrid = class(TTyCustomControl)
  private
    FPanel: TWinControl;
    FScrollBar: TTyScrollBar;
    FDataLink: TDataLink;
    FOrientation: TTyDBCtrlGridOrientation;
    FPanelBorder: TTyDBCtrlGridBorder;
    FRowCount, FColCount, FPanelWidth, FPanelHeight: Integer;
    FVisibleRows, FVisibleCols, FCellWidth, FCellHeight: Integer;
    FAllowInsert, FAllowDelete: Boolean;
    FUpdatingLayout, FUpdatingBar, FPaintingPanels: Boolean;
    FOnPaintPanel: TTyDBCtrlGridPaintPanelEvent;
    function GetDataSource: TDataSource;
    procedure SetDataSource(AValue: TDataSource);
    function GetPanelCount: Integer;
    function GetPanelIndex: Integer;
    procedure SetPanelIndex(AValue: Integer);
    procedure SetRowCount(AValue: Integer);
    procedure SetColCount(AValue: Integer);
    procedure SetPanelWidth(AValue: Integer);
    procedure SetPanelHeight(AValue: Integer);
    procedure SetOrientation(AValue: TTyDBCtrlGridOrientation);
    procedure SetPanelBorder(AValue: TTyDBCtrlGridBorder);
    function GetSelectedColor: TColor;
    procedure SetSelectedColor(AValue: TColor);
    function PanelAt(X, Y: Integer): Integer;
    procedure ResizeToPanels;
    procedure UpdateLayout;
    procedure UpdatePanels;
    procedure UpdateScrollBar;
    procedure ScrollBarChanged(Sender: TObject);
    procedure UpdateChildSources(AControl: TControl; AOld, ANew: TDataSource);
    procedure CMGetDataLink(var Message: TLMessage); message CM_GETDATALINK;
  protected
    function GetChildParent: TComponent; override;
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
    procedure Loaded; override;
    procedure SetParent(AParent: TWinControl); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Resize; override;
    procedure SetController(AValue: TTyCustomStyleController); override;
    procedure StyleLayoutChanged; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure Paint; override;
    procedure DrawPanel(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHasRecord: Boolean); virtual;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function GetStyleTypeKey: string; override;
    function PanelRect(AIndex: Integer): TRect;
    property Panel: TWinControl read FPanel;
    property PanelCount: Integer read GetPanelCount;
    property PanelIndex: Integer read GetPanelIndex write SetPanelIndex;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    property RowCount: Integer read FRowCount write SetRowCount default 3;
    property ColCount: Integer read FColCount write SetColCount default 1;
    property PanelWidth: Integer read FPanelWidth write SetPanelWidth default 200;
    property PanelHeight: Integer read FPanelHeight write SetPanelHeight default 72;
    property Orientation: TTyDBCtrlGridOrientation read FOrientation write SetOrientation
      default cgoVertical;
    property PanelBorder: TTyDBCtrlGridBorder read FPanelBorder write SetPanelBorder
      default cgbSingle;
    property SelectedColor: TColor read GetSelectedColor write SetSelectedColor stored False;
    property AllowInsert: Boolean read FAllowInsert write FAllowInsert default True;
    property AllowDelete: Boolean read FAllowDelete write FAllowDelete default True;
    property OnPaintPanel: TTyDBCtrlGridPaintPanelEvent read FOnPaintPanel write FOnPaintPanel;
    property TabStop default True;
  end;

  TTyDBCtrlGrid = class(TTyCustomDBCtrlGrid)
  published
    property Version;
    property Align;
    property Anchors;
    property BorderSpacing;
    property Constraints;
    property DataSource;
    property RowCount;
    property ColCount;
    property Orientation;
    property PanelWidth;
    property PanelHeight;
    property PanelBorder;
    property AllowInsert;
    property AllowDelete;
    property SelectedColor;
    property Enabled;
    property Font;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property PopupMenu;
    property TabOrder;
    property TabStop;
    property Visible;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property OnClick;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    property OnPaintPanel;
    property OnResize;
  end;

implementation

uses
  Math, TypInfo, DBCtrls, LCLIntf, LCLType,
  tyControls.Types, tyControls.Painter, tyControls.StyleModel, tyControls.ColorMath,
  tyControls.Css.Parser, tyControls.RichEdit;

const
  CSelectedToken = '--dbctrlgrid-selected-bg';

type
  TControlAccess = class(TControl);
  TWinControlAccess = class(TWinControl);
  TCustomControlAccess = class(TCustomControl);
  TDataLinkAccess = class(TDataLink);

  TTyDBCtrlGridLink = class(TDataLink)
  private
    FGrid: TTyCustomDBCtrlGrid;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure RecordChanged(Field: TField); override;
  public
    constructor Create(AGrid: TTyCustomDBCtrlGrid);
  end;

  TRecordPanel = class(TTyCustomControl)
  private
    FGrid: TTyCustomDBCtrlGrid;
    procedure CMControlListChange(var Message: TLMessage); message CM_CONTROLLISTCHANGE;
  protected
    function CurrentStates: TTyStateSet; override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    function GetStyleTypeKey: string; override;
  end;

  { One detached replica per paint, reused for every non-current buffer. Refreshing
    copies through their own links keeps focus, text selection and pending edits in
    the live controls independent of painting. }
  TPanelReplica = class
  private
    FSource: TDataSource;
    FRoot: TRecordPanel;
    FOrigins, FCopies, FLinks: TFPList;
    procedure SuppressMethods(Writer: TWriter; Instance: TPersistent;
      PropInfo: PPropInfo; const MethodValue, DefMethodValue: TMethod; var Handled: Boolean);
    procedure CopyChildren(ALive, ACopy: TWinControl);
    procedure CopyReferences(ALive, ACopy: TControl; ASource: TDataSource);
  public
    constructor Create(AGrid: TTyCustomDBCtrlGrid);
    destructor Destroy; override;
    procedure Paint(ACanvas: TCanvas; const ARect: TRect);
  end;

function ControlLink(AControl: TControl): TDataLink;
begin
  Result := TDataLink(Pointer(AControl.Perform(CM_GETDATALINK, 0, 0)));
end;

constructor TRecordPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls, csNoDesignSelectable] - [csSetCaption];
  TabStop := False;
end;

function TRecordPanel.GetStyleTypeKey: string;
begin
  Result := 'TyDBCtrlGridPanel';
end;

function TRecordPanel.CurrentStates: TTyStateSet;
begin
  Result := inherited CurrentStates;
  if (FGrid <> nil) and (FGrid.PanelIndex >= 0) then Include(Result, tysSelected);
end;

procedure TRecordPanel.CMControlListChange(var Message: TLMessage);
begin
  inherited;
  if (FGrid = nil) or (csDestroying in FGrid.ComponentState) then Exit;
  if Message.LParam <> 0 then
    FGrid.UpdateChildSources(TControl(Pointer(Message.WParam)), nil, FGrid.DataSource)
  else if FGrid.DataSource <> nil then
    FGrid.UpdateChildSources(TControl(Pointer(Message.WParam)), FGrid.DataSource, nil);
  FGrid.Invalidate;
end;

procedure TRecordPanel.Paint;
begin
  if FGrid <> nil then
    FGrid.DrawPanel(Canvas, FGrid.PanelIndex, ClientRect, FGrid.PanelIndex >= 0,
      FGrid.PanelIndex >= 0);
end;

constructor TPanelReplica.Create(AGrid: TTyCustomDBCtrlGrid);
var
  I: Integer;
begin
  inherited Create;
  FOrigins := TFPList.Create;
  FCopies := TFPList.Create;
  FLinks := TFPList.Create;
  FRoot := TRecordPanel.Create(nil);
  FRoot.Font.PixelsPerInch := AGrid.Panel.Font.PixelsPerInch;
  FRoot.Font.Assign(AGrid.Panel.Font);
  FRoot.Enabled := AGrid.IsEnabled;
  FRoot.Controller := AGrid.ActiveController;
  FRoot.StyleClass := AGrid.StyleClass;
  FRoot.SetBounds(0, 0, AGrid.Panel.Width, AGrid.Panel.Height);
  FRoot.DisableAlign;
  FSource := TDataSource.Create(nil);
  FSource.AutoEdit := False;
  FSource.DataSet := AGrid.FDataLink.DataSet;
  CopyChildren(AGrid.Panel, FRoot);
  for I := 0 to FOrigins.Count - 1 do
    CopyReferences(TControl(FOrigins[I]), TControl(FCopies[I]), AGrid.DataSource);
end;

destructor TPanelReplica.Destroy;
begin
  FRoot.Free;
  FSource.Free;
  FLinks.Free;
  FCopies.Free;
  FOrigins.Free;
  inherited Destroy;
end;

procedure TPanelReplica.SuppressMethods(Writer: TWriter; Instance: TPersistent;
  PropInfo: PPropInfo; const MethodValue, DefMethodValue: TMethod; var Handled: Boolean);
begin
  Handled := True;
end;

procedure TPanelReplica.CopyChildren(ALive, ACopy: TWinControl);
var
  I, BuiltIns: Integer;
  Live, Copy: TControl;
  Writer: TWriter;
  Stream: TMemoryStream;
begin
  BuiltIns := ACopy.ControlCount;
  for I := 0 to ALive.ControlCount - 1 do
  begin
    Live := ALive.Controls[I];
    if not Live.Visible or (Live is TTyCustomDBCtrlGrid) then Continue;
    if (I < BuiltIns) and (Live.Owner = ALive) and
      (Live.ClassType = ACopy.Controls[I].ClassType) then Continue;
    Copy := TControlClass(Live.ClassType).Create(FRoot);
    Copy.Parent := ACopy;
    Stream := TMemoryStream.Create;
    try
      Writer := TWriter.Create(Stream, 1024);
      try
        Writer.IgnoreChildren := True;
        Writer.OnWriteMethodProperty := @SuppressMethods;
        Writer.WriteRootComponent(Live);
      finally
        Writer.Free;
      end;
      Stream.Position := 0;
      Stream.ReadComponent(Copy);
      { References are remapped by instance below. Discard the root reader's
        generated name, which can be identical for multiple unnamed controls. }
      Copy.Name := '';
    finally
      Stream.Free;
    end;
    { The LFM stores logical font sizes and the reader creates a design-PPI font.
      The live template is already scaled to this monitor. }
    TControlAccess(Copy).Font.PixelsPerInch := TControlAccess(Live).Font.PixelsPerInch;
    TControlAccess(Copy).Font.Assign(TControlAccess(Live).Font);
    Copy.SetBounds(Live.Left, Live.Top, Live.Width, Live.Height);
    FOrigins.Add(Live);
    FCopies.Add(Copy);
    if Live is TWinControl then
    begin
      TWinControl(Copy).DisableAlign;
      CopyChildren(TWinControl(Live), TWinControl(Copy));
    end;
  end;
end;

procedure TPanelReplica.CopyReferences(ALive, ACopy: TControl; ASource: TDataSource);
var
  Props: PPropList;
  I, Count, Index: Integer;
  Value: TObject;
  Link: TDataLink;
begin
  Count := GetPropList(ALive, Props);
  try
    for I := 0 to Count - 1 do
    begin
      if (Props^[I]^.PropType^.Kind <> tkClass) or (Props^[I]^.SetProc = nil) or
        SameText(Props^[I]^.Name, 'Action') or SameText(Props^[I]^.Name, 'DataSource') then
        Continue;
      Value := GetObjectProp(ALive, Props^[I]);
      if not (Value is TComponent) then Continue;
      Index := FOrigins.IndexOf(Value);
      if Index >= 0 then Value := TObject(FCopies[Index]);
      SetObjectProp(ACopy, Props^[I], Value);
    end;
  finally
    FreeMem(Props);
  end;

  Link := ControlLink(ALive);
  if (Link = nil) or (Link.DataSource <> ASource) then Exit;
  Link := ControlLink(ACopy);
  if Link = nil then Exit;
  if IsPublishedProp(ACopy, 'DataSource') then
    SetObjectProp(ACopy, 'DataSource', FSource)
  else
    Link.DataSource := FSource;
  FLinks.Add(Link);
end;

procedure PaintReplicaChildren(ACanvas: TCanvas; AParent: TWinControl;
  const AScale: TTyCanvasScale);
var
  I, Saved: Integer;
  Child: TControl;
  ChildCanvas: TCanvas;
  R: TRect;
  DC: HDC;
begin
  DC := ACanvas.Handle;
  for I := 0 to AParent.ControlCount - 1 do
  begin
    Child := AParent.Controls[I];
    if not Child.Visible or (Child.Width <= 0) or (Child.Height <= 0) then Continue;
    if Child is TCustomControl then ChildCanvas := TCustomControlAccess(Child).Canvas
    else if Child is TGraphicControl then ChildCanvas := TGraphicControl(Child).Canvas
    else Continue;
    R := TyCanvasRect(ACanvas, Child.BoundsRect);
    Saved := SaveDC(DC);
    try
      TyRegisterRasterCanvas(ChildCanvas, AScale);
      MoveWindowOrg(DC, R.Left, R.Top);
      IntersectClipRect(DC, 0, 0, R.Right - R.Left, R.Bottom - R.Top);
      if Child is TCustomControl then
      begin
        if Child is TTyCustomRichEdit then TTyCustomRichEdit(Child).FinishLoading;
        TCustomControlAccess(Child).PaintWindow(DC);
        PaintReplicaChildren(ACanvas, TWinControl(Child), AScale);
      end
      else
        Child.Perform(LM_PAINT, WParam(DC), 0);
    finally
      TyUnregisterRasterCanvas(ChildCanvas);
      RestoreDC(DC, Saved);
    end;
  end;
end;

procedure TPanelReplica.Paint(ACanvas: TCanvas; const ARect: TRect);
var
  I, Saved: Integer;
  DC: HDC;
  R: TRect;
begin
  for I := 0 to FLinks.Count - 1 do
    TDataLinkAccess(FLinks[I]).RecordChanged(nil);
  DC := ACanvas.Handle;
  R := TyCanvasRect(ACanvas, ARect);
  Saved := SaveDC(DC);
  try
    MoveWindowOrg(DC, R.Left, R.Top);
    IntersectClipRect(DC, 0, 0, R.Right - R.Left, R.Bottom - R.Top);
    PaintReplicaChildren(ACanvas, FRoot, TyCanvasDeviceScale(ACanvas));
  finally
    RestoreDC(DC, Saved);
  end;
end;

constructor TTyDBCtrlGridLink.Create(AGrid: TTyCustomDBCtrlGrid);
begin
  inherited Create;
  FGrid := AGrid;
  VisualControl := True;
end;

procedure TTyDBCtrlGridLink.ActiveChanged;
begin
  inherited ActiveChanged;
  FGrid.UpdatePanels;
end;

procedure TTyDBCtrlGridLink.DataSetChanged;
begin
  inherited DataSetChanged;
  FGrid.UpdatePanels;
end;

procedure TTyDBCtrlGridLink.RecordChanged(Field: TField);
begin
  inherited RecordChanged(Field);
  if Field <> nil then FGrid.Invalidate;
end;

constructor TTyCustomDBCtrlGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csAcceptsControls, csSetCaption] + [csOpaque];
  TabStop := True;
  FAllowInsert := True;
  FAllowDelete := True;
  FColCount := 1;
  FRowCount := 3;
  FPanelWidth := 200;
  FPanelHeight := 72;
  FPanelBorder := cgbSingle;
  FDataLink := TTyDBCtrlGridLink.Create(Self);
  FPanel := TRecordPanel.Create(Self);
  TRecordPanel(FPanel).FGrid := Self;
  FPanel.Parent := Self;
  FScrollBar := TTyScrollBar.Create(Self);
  FScrollBar.ControlStyle := FScrollBar.ControlStyle + [csNoDesignSelectable];
  FScrollBar.Parent := Self;
  FScrollBar.AutoHide := sbahNever;
  FScrollBar.AnimationsEnabled := False;
  FScrollBar.OnChange := @ScrollBarChanged;
  ResizeToPanels;
end;

destructor TTyCustomDBCtrlGrid.Destroy;
begin
  if FPanel <> nil then TRecordPanel(FPanel).FGrid := nil;
  FreeAndNil(FDataLink);
  inherited Destroy;
end;

function TTyCustomDBCtrlGrid.GetStyleTypeKey: string;
begin
  Result := 'TyDBCtrlGrid';
end;

function TTyCustomDBCtrlGrid.GetChildParent: TComponent;
begin
  Result := FPanel;
end;

procedure TTyCustomDBCtrlGrid.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  TWinControlAccess(FPanel).GetChildren(Proc, Root);
end;

procedure TTyCustomDBCtrlGrid.Loaded;
begin
  inherited Loaded;
  UpdateChildSources(FPanel, nil, DataSource);
  UpdateLayout;
end;

procedure TTyCustomDBCtrlGrid.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  UpdateLayout;
end;

procedure TTyCustomDBCtrlGrid.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
    SetDataSource(nil);
end;

procedure TTyCustomDBCtrlGrid.CMGetDataLink(var Message: TLMessage);
begin
  Message.Result := PtrUInt(FDataLink);
end;

function TTyCustomDBCtrlGrid.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

procedure TTyCustomDBCtrlGrid.SetDataSource(AValue: TDataSource);
var
  Old: TDataSource;
begin
  Old := DataSource;
  if Old = AValue then Exit;
  ChangeDataSource(Self, FDataLink, AValue);
  UpdateChildSources(FPanel, Old, AValue);
  UpdatePanels;
end;

procedure TTyCustomDBCtrlGrid.UpdateChildSources(AControl: TControl;
  AOld, ANew: TDataSource);
var
  Link: TDataLink;
  I: Integer;
begin
  if AControl is TTyCustomDBCtrlGrid then Exit;
  Link := ControlLink(AControl);
  if (Link <> nil) and ((Link.DataSource = AOld) or (Link.DataSource = nil)) then
  begin
    if IsPublishedProp(AControl, 'DataSource') then SetObjectProp(AControl, 'DataSource', ANew)
    else Link.DataSource := ANew;
  end;
  if AControl is TWinControl then
    for I := 0 to TWinControl(AControl).ControlCount - 1 do
      UpdateChildSources(TWinControl(AControl).Controls[I], AOld, ANew);
end;

procedure TTyCustomDBCtrlGrid.ResizeToPanels;
var
  W, H, ScrollSize: Integer;
begin
  if csLoading in ComponentState then Exit;
  if Align = alNone then
  begin
    ScrollSize := Max(1, MulDiv(StyleMetric('--scrollbar-size', TyScrollbarSize),
      Font.PixelsPerInch, TyDesignPPI));
    W := MulDiv(FPanelWidth, Font.PixelsPerInch, TyDesignPPI) * FColCount;
    H := MulDiv(FPanelHeight, Font.PixelsPerInch, TyDesignPPI) * FRowCount;
    if FOrientation = cgoVertical then Inc(W, ScrollSize)
    else Inc(H, ScrollSize);
    SetBounds(Left, Top, W, H);
  end;
  UpdateLayout;
end;

procedure TTyCustomDBCtrlGrid.Resize;
begin
  inherited Resize;
  UpdateLayout;
end;

procedure TTyCustomDBCtrlGrid.SetController(AValue: TTyCustomStyleController);
begin
  inherited SetController(AValue);
  if FPanel <> nil then TRecordPanel(FPanel).Controller := AValue;
  if FScrollBar <> nil then FScrollBar.Controller := AValue;
end;

procedure TTyCustomDBCtrlGrid.StyleLayoutChanged;
var
  Ink: TTyColor;
begin
  inherited StyleLayoutChanged;
  if FPanel <> nil then
  begin
    TRecordPanel(FPanel).StyleClass := StyleClass;
    if OwnStyleColor(CSelectedToken, Ink) then
      TRecordPanel(FPanel).StyleOverride := 'background: ' + TyColorToHex(Ink)
    else
      TRecordPanel(FPanel).StyleOverride := '';
  end;
  UpdateLayout;
end;

procedure TTyCustomDBCtrlGrid.DoEnter;
begin
  inherited DoEnter;
  FPanel.Invalidate;
end;

procedure TTyCustomDBCtrlGrid.DoExit;
begin
  inherited DoExit;
  FPanel.Invalidate;
end;

procedure TTyCustomDBCtrlGrid.UpdateLayout;
var
  ScrollSize, ViewWidth, ViewHeight: Integer;
begin
  if (FScrollBar = nil) or FUpdatingLayout or (csLoading in ComponentState) or
    (csDestroying in ComponentState) then Exit;
  FUpdatingLayout := True;
  try
    ScrollSize := Max(1, MulDiv(StyleMetric('--scrollbar-size', TyScrollbarSize),
      Font.PixelsPerInch, TyDesignPPI));
    ViewWidth := ClientWidth;
    ViewHeight := ClientHeight;
    if FOrientation = cgoVertical then
    begin
      FScrollBar.Kind := sbVertical;
      Dec(ViewWidth, ScrollSize);
      FScrollBar.SetBounds(Max(0, ViewWidth), 0, ScrollSize, ViewHeight);
    end
    else
    begin
      FScrollBar.Kind := sbHorizontal;
      Dec(ViewHeight, ScrollSize);
      FScrollBar.SetBounds(0, Max(0, ViewHeight), ViewWidth, ScrollSize);
    end;
    FCellWidth := Max(1, Min(ViewWidth, MulDiv(FPanelWidth, Font.PixelsPerInch, TyDesignPPI)));
    FCellHeight := Max(1, Min(ViewHeight, MulDiv(FPanelHeight, Font.PixelsPerInch, TyDesignPPI)));
    FVisibleCols := EnsureRange(ViewWidth div FCellWidth, 1, FColCount);
    FVisibleRows := EnsureRange(ViewHeight div FCellHeight, 1, FRowCount);
    FDataLink.BufferCount := FVisibleCols * FVisibleRows;
  finally
    FUpdatingLayout := False;
  end;
  UpdatePanels;
end;

function TTyCustomDBCtrlGrid.PanelRect(AIndex: Integer): TRect;
var
  X, Y: Integer;
begin
  if (AIndex < 0) or (AIndex >= FVisibleCols * FVisibleRows) then
    Exit(Rect(0, 0, 0, 0));
  if FOrientation = cgoVertical then
  begin
    X := AIndex mod FVisibleCols;
    Y := AIndex div FVisibleCols;
  end
  else
  begin
    X := AIndex div FVisibleRows;
    Y := AIndex mod FVisibleRows;
  end;
  Result := Bounds(X * FCellWidth, Y * FCellHeight, FCellWidth, FCellHeight);
end;

function TTyCustomDBCtrlGrid.PanelAt(X, Y: Integer): Integer;
begin
  if (X < 0) or (Y < 0) or (X >= FVisibleCols * FCellWidth) or
    (Y >= FVisibleRows * FCellHeight) then Exit(-1);
  if FOrientation = cgoVertical then
    Result := (Y div FCellHeight) * FVisibleCols + X div FCellWidth
  else
    Result := (X div FCellWidth) * FVisibleRows + Y div FCellHeight;
end;

function TTyCustomDBCtrlGrid.GetPanelCount: Integer;
begin
  Result := 0;
  if FDataLink.Active and not FDataLink.DataSet.IsUniDirectional then
    Result := FDataLink.RecordCount;
end;

function TTyCustomDBCtrlGrid.GetPanelIndex: Integer;
begin
  Result := -1;
  if PanelCount > 0 then
    Result := EnsureRange(FDataLink.ActiveRecord, 0, PanelCount - 1);
end;

procedure TTyCustomDBCtrlGrid.SetPanelIndex(AValue: Integer);
begin
  if (AValue >= 0) and (AValue < PanelCount) and (AValue <> PanelIndex) and
    not FPaintingPanels then
    FDataLink.DataSet.MoveBy(AValue - PanelIndex);
end;

procedure TTyCustomDBCtrlGrid.UpdatePanels;
var
  Index: Integer;
begin
  if (FScrollBar = nil) or FUpdatingLayout or FPaintingPanels or
    (csLoading in ComponentState) or (csDestroying in ComponentState) then Exit;
  Index := PanelIndex;
  FPanel.BoundsRect := PanelRect(Max(0, Index));
  FPanel.Visible := (Index >= 0) or (csDesigning in ComponentState);
  FPanel.Invalidate;
  UpdateScrollBar;
  Invalidate;
end;

procedure TTyCustomDBCtrlGrid.UpdateScrollBar;
var
  Data: TDataSet;
  CanScroll: Boolean;
begin
  if FUpdatingBar then Exit;
  FUpdatingBar := True;
  try
    Data := FDataLink.DataSet;
    CanScroll := (PanelCount > 0);
    FScrollBar.Enabled := CanScroll;
    if not CanScroll then
    begin
      FScrollBar.Max := 0;
      FScrollBar.Position := 0;
    end
    else if Data.IsSequenced then
    begin
      FScrollBar.Max := Max(0, Data.RecordCount - 1);
      FScrollBar.PageSize := FDataLink.BufferCount;
      FScrollBar.LargeChange := FDataLink.BufferCount;
      FScrollBar.Position := Max(0, Data.RecNo - 1);
    end
    else
    begin
      FScrollBar.Max := 4;
      FScrollBar.PageSize := 0;
      FScrollBar.LargeChange := 2;
      if Data.BOF then FScrollBar.Position := 0
      else if Data.EOF then FScrollBar.Position := 4
      else FScrollBar.Position := 2;
    end;
  finally
    FUpdatingBar := False;
  end;
end;

procedure TTyCustomDBCtrlGrid.ScrollBarChanged(Sender: TObject);
var
  Data: TDataSet;
begin
  if FUpdatingBar or FPaintingPanels or (PanelCount = 0) then Exit;
  Data := FDataLink.DataSet;
  if Data.IsSequenced then
    Data.RecNo := FScrollBar.Position + 1
  else if FScrollBar.Position < 2 then
    FDataLink.DataSet.MoveBy(-1)
  else if FScrollBar.Position > 2 then
    FDataLink.DataSet.MoveBy(1);
  UpdateScrollBar;
end;

procedure TTyCustomDBCtrlGrid.SetRowCount(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 256);
  if FRowCount = AValue then Exit;
  FRowCount := AValue;
  ResizeToPanels;
end;

procedure TTyCustomDBCtrlGrid.SetColCount(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 256);
  if FColCount = AValue then Exit;
  FColCount := AValue;
  ResizeToPanels;
end;

procedure TTyCustomDBCtrlGrid.SetPanelWidth(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 32767);
  if FPanelWidth = AValue then Exit;
  FPanelWidth := AValue;
  ResizeToPanels;
end;

procedure TTyCustomDBCtrlGrid.SetPanelHeight(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 32767);
  if FPanelHeight = AValue then Exit;
  FPanelHeight := AValue;
  ResizeToPanels;
end;

procedure TTyCustomDBCtrlGrid.SetOrientation(AValue: TTyDBCtrlGridOrientation);
begin
  if FOrientation = AValue then Exit;
  FOrientation := AValue;
  ResizeToPanels;
end;

procedure TTyCustomDBCtrlGrid.SetPanelBorder(AValue: TTyDBCtrlGridBorder);
begin
  if FPanelBorder = AValue then Exit;
  FPanelBorder := AValue;
  FPanel.Invalidate;
  Invalidate;
end;

function TTyCustomDBCtrlGrid.GetSelectedColor: TColor;
var
  Ink: TTyColor;
begin
  if OwnStyleColor(CSelectedToken, Ink) then Result := TyColorToLCL(Ink)
  else Result := clDefault;
end;

procedure TTyCustomDBCtrlGrid.SetSelectedColor(AValue: TColor);
var
  CSS: string;
begin
  CSS := '';
  if AValue <> clDefault then
    CSS := TyColorToHex(TyColorFromLCL(AValue), False);
  StyleOverride := TyOverrideWith(StyleOverride, CSelectedToken, CSS);
  FPanel.Invalidate;
end;

procedure TTyCustomDBCtrlGrid.DrawPanel(ACanvas: TCanvas; AIndex: Integer;
  const ARect: TRect; ASelected, AHasRecord: Boolean);
var
  Painter: TTyPainter;
  Style: TTyStyleSet;
  States: TTyStateSet;
  SelectedInk: TTyColor;
begin
  States := [];
  if ASelected then Include(States, tysSelected);
  if ASelected and Focused then Include(States, tysFocused);
  if not Enabled then Include(States, tysDisabled);
  Style := PartStyle('TyDBCtrlGridPanel', StyleClass, States);
  if ASelected and OwnStyleColor(CSelectedToken, SelectedInk) then
  begin
    Style.Background.Kind := tfkSolid;
    Style.Background.Color := SelectedInk;
  end;
  if FPanelBorder = cgbNone then Style.BorderWidth := 0;
  Painter := TTyPainter.Create;
  try
    Painter.BeginPaint(ACanvas, ARect, Font.PixelsPerInch);
    DrawFrame(Painter, Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top), Style);
    Painter.EndPaint;
  finally
    Painter.Free;
  end;
  if AHasRecord and Assigned(FOnPaintPanel) then
    FOnPaintPanel(Self, ACanvas, AIndex, TyCanvasRect(ACanvas, ARect), ASelected);
end;

procedure TTyCustomDBCtrlGrid.Paint;
var
  Painter: TTyPainter;
  I, Count, Current, Saved, PaintDC: Integer;
  R, ClipR: TRect;
  Replica: TPanelReplica;
begin
  if FPaintingPanels or (FVisibleRows * FVisibleCols = 0) then Exit;
  Painter := TTyPainter.Create;
  try
    Painter.BeginPaint(Canvas, ClientRect, Font.PixelsPerInch);
    DrawFrame(Painter, ClientRect, CurrentStyle);
    Painter.EndPaint;
  finally
    Painter.Free;
  end;
  Count := PanelCount;
  Current := PanelIndex;
  Replica := nil;
  FPaintingPanels := True;
  try
    if (Count > 1) and (FPanel.ControlCount > 0) then Replica := TPanelReplica.Create(Self);
    for I := 0 to FVisibleRows * FVisibleCols - 1 do
    begin
      if (I = Current) or ((I = 0) and (csDesigning in ComponentState)) then Continue;
      R := PanelRect(I);
      ClipR := TyCanvasRect(Canvas, R);
      if not RectVisible(Canvas.Handle, ClipR) then Continue;
      PaintDC := SaveDC(Canvas.Handle);
      try
        IntersectClipRect(Canvas.Handle, ClipR.Left, ClipR.Top, ClipR.Right, ClipR.Bottom);
        if I < Count then
        begin
          Saved := FDataLink.ActiveRecord;
          FDataLink.ActiveRecord := I;
          try
            DrawPanel(Canvas, I, R, False, True);
            if Replica <> nil then Replica.Paint(Canvas, R);
          finally
            if FDataLink.Active then FDataLink.ActiveRecord := Saved;
          end;
        end
        else
          DrawPanel(Canvas, I, R, False, False);
      finally
        RestoreDC(Canvas.Handle, PaintDC);
      end;
    end;
  finally
    Replica.Free;
    FPaintingPanels := False;
  end;
end;

procedure TTyCustomDBCtrlGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  PanelIndex := PanelAt(X, Y);
end;

procedure TTyCustomDBCtrlGrid.KeyDown(var Key: Word; Shift: TShiftState);
var
  ColStep, RowStep: Integer;
  Data: TDataSet;
begin
  inherited KeyDown(Key, Shift);
  Data := FDataLink.DataSet;
  if FPaintingPanels or (Data = nil) or not FDataLink.Active or Data.IsUniDirectional or
    (Shift <> []) then Exit;
  ColStep := 1;
  RowStep := 1;
  if FOrientation = cgoVertical then RowStep := FVisibleCols else ColStep := FVisibleRows;
  case Key of
    VK_LEFT: FDataLink.DataSet.MoveBy(-ColStep);
    VK_RIGHT: FDataLink.DataSet.MoveBy(ColStep);
    VK_UP: FDataLink.DataSet.MoveBy(-RowStep);
    VK_DOWN: FDataLink.DataSet.MoveBy(RowStep);
    VK_PRIOR: FDataLink.DataSet.MoveBy(-FDataLink.BufferCount);
    VK_NEXT: FDataLink.DataSet.MoveBy(FDataLink.BufferCount);
    VK_HOME: Data.First;
    VK_END: Data.Last;
    VK_INSERT: if FAllowInsert and Data.CanModify then Data.Insert;
    VK_DELETE: if FAllowDelete and Data.CanModify and not Data.IsEmpty then Data.Delete;
    VK_ESCAPE: if Data.State in dsEditModes then Data.Cancel;
  else
    Exit;
  end;
  Key := 0;
end;

function TTyCustomDBCtrlGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  Step: Integer;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if Result or FPaintingPanels or (PanelCount = 0) or (WheelDelta = 0) then Exit;
  Step := Max(1, Abs(WheelDelta) div 120);
  if WheelDelta > 0 then Step := -Step;
  FDataLink.DataSet.MoveBy(Step);
  Result := True;
end;

initialization
  RegisterClass(TTyDBCtrlGrid);
  TyTryRegisterTypeKeyParent('TyDBCtrlGrid', 'TyPanel');
  TyTryRegisterTypeKeyParent('TyDBCtrlGridPanel', 'TyPanel');
end.
