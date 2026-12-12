unit test.editbutton.second;
{$mode objfpc}{$H+}

{ #434: TTyEditButton's second button (SecondButton, OnSecondButtonClick) -- VCL TButtonedEdit's
  button at each side -- and the drop-down menu either button may open.

  Pixel cases use the same theme test.editbutton does: the field white, TyButton green at rest,
  red hovered, blue pressed, yellow disabled; RenderTo with DoubleBuffered set both ways. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms, LCLType, LMessages, ImgList,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Edit, tyControls.Menu,
  tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.EditButton, tyControls.ComboEdit;

type
  TEditSecondButtonTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FEd: TTyEditButton;
    FMainClicks, FSecondClicks: Integer;
    FLog: string;
    procedure CountMain(Sender: TObject);
    procedure CountSecond(Sender: TObject);
    procedure Build;
    function SecondCenter: TPoint;
    function MainCenter: TPoint;
    function TextPoint: TPoint;
    function PixelAt(const APt: TPoint; ADoubleBuffered: Boolean): TBGRAPixel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheSecondButtonIsHiddenUntilVisible;
    procedure TestOppositeTakesTheOtherSide;
    procedure TestOppositeFollowsLayout;
    procedure TestBesideSitsBetweenTheMainButtonAndTheText;
    procedure TestEachButtonFiresItsOwnEvent;
    procedure TestASecondButtonThatIsOffDoesNothing;
    procedure TestADropDownMenuOpensOnThePressAfterTheEvent;
    procedure TestAFreedMenuIsDropped;
    procedure TestTheSecondButtonStreams;
    procedure TestTheHintOverTheSecondButton;
    procedure TestTheCursorOverTheSecondButton;
    procedure TestTheSecondButtonTakesTheEditsImages;
    procedure TestTheSecondButtonLightsOnItsOwn;
    procedure TestAComboEditKeepsThePaddingBesideASecondButton;
  end;

implementation

type
  TEdX2 = class(TTyEditButton)
  public
    FPopped: TTyPopupMenu;
    FPoppedAt: TRect;
    FLogTo: ^string;
    procedure PopupButtonMenu(AMenu: TTyPopupMenu; const AButtonRect: TRect); override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure DoMove(X, Y: Integer; AShift: TShiftState = []);
    procedure DoPress(X, Y: Integer);
    procedure DoRelease(X, Y: Integer);
    procedure DoLeave;
    function TextStart(APPI: Integer): Integer;
    function RightRes(APPI: Integer): Integer;
    function LeftRes(APPI: Integer): Integer;
    function PadLeft: Integer;
    function SecondStates: TTyStateSet;
    function MainStates: TTyStateSet;
  end;

  TComboX2 = class(TTyComboEdit)
  public
    function RightInset(APPI: Integer): Integer;
    function PadRight: Integer;
    function Second: TTyEditSecondButton;
  end;

  { A root that writes the components it owns, as a form does. }
  THolder = class(TComponent)
  public
    FEdit: TTyEditButton;
    FMenu: TTyPopupMenu;
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
  end;

procedure THolder.GetChildren(Proc: TGetChildProc; Root: TComponent);
var
  i: Integer;
begin
  for i := 0 to ComponentCount - 1 do Proc(Components[i]);
end;

const
  cCss =
    'TyEdit { background: #FFFFFF; color: #000000; border-color: #808080; ' +
      'border-width: 1px; border-radius: 0px; padding: 4px 6px; }' +
    'TyButton { background: #00FF00; color: #000000; }' +
    'TyButton:hover { background: #FF0000; color: #000000; }' +
    'TyButton:active { background: #0000FF; color: #FFFFFF; }' +
    'TyButton:disabled { background: #FFFF00; color: #808080; }';

procedure TEdX2.PopupButtonMenu(AMenu: TTyPopupMenu; const AButtonRect: TRect);
begin
  FPopped := AMenu;
  FPoppedAt := AButtonRect;
  if FLogTo <> nil then FLogTo^ := FLogTo^ + 'menu;';
end;

procedure TEdX2.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

procedure TEdX2.DoMove(X, Y: Integer; AShift: TShiftState);
begin
  MouseMove(AShift, X, Y);
end;

procedure TEdX2.DoPress(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TEdX2.DoRelease(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TEdX2.DoLeave;
begin
  MouseLeave;
end;

function TEdX2.TextStart(APPI: Integer): Integer;
begin
  Result := TextStartX(APPI);
end;

function TEdX2.RightRes(APPI: Integer): Integer;
begin
  Result := RightReserve(APPI);
end;

function TEdX2.LeftRes(APPI: Integer): Integer;
begin
  Result := LeftReserve(APPI);
end;

function TEdX2.PadLeft: Integer;
begin
  Result := CurrentStyle.Padding.Left;
end;

function TEdX2.SecondStates: TTyStateSet;
begin
  Result := SecondButtonStates;
end;

function TEdX2.MainStates: TTyStateSet;
begin
  Result := ButtonStates;
end;

function TComboX2.RightInset(APPI: Integer): Integer;
begin
  Result := TextRightInset(APPI);
end;

function TComboX2.PadRight: Integer;
begin
  Result := CurrentStyle.Padding.Right;
end;

function TComboX2.Second: TTyEditSecondButton;
begin
  Result := SecondButton;
end;

function IsColor(const C: TBGRAPixel; R, G, B: Byte): Boolean;
begin
  Result := (Abs(C.red - R) < 40) and (Abs(C.green - G) < 40) and (Abs(C.blue - B) < 40);
end;

function PxStr(const C: TBGRAPixel): string;
begin
  Result := Format('(%d,%d,%d)', [C.red, C.green, C.blue]);
end;

{ TEditSecondButtonTest }

procedure TEditSecondButtonTest.CountMain(Sender: TObject);
begin
  Inc(FMainClicks);
  FLog := FLog + 'main;';
end;

procedure TEditSecondButtonTest.CountSecond(Sender: TObject);
begin
  Inc(FSecondClicks);
  FLog := FLog + 'second;';
end;

procedure TEditSecondButtonTest.SetUp;
begin
  FMainClicks := 0;
  FSecondClicks := 0;
  FLog := '';
end;

procedure TEditSecondButtonTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
  FEd := nil;
end;

procedure TEditSecondButtonTest.Build;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cCss);
  FForm := TForm.CreateNew(nil);
  FForm.Color := clWhite;
  FForm.SetBounds(-4000, -4000, 400, 160);
  FEd := TEdX2.Create(FForm);
  TEdX2(FEd).FLogTo := @FLog;
  FEd.Controller := FCtl;
  FEd.Font.PixelsPerInch := 96;
  FEd.Parent := FForm;
  FEd.SetBounds(10, 10, 200, 28);
  FEd.OnButtonClick := @CountMain;
  FEd.OnSecondButtonClick := @CountSecond;
end;

function TEditSecondButtonTest.SecondCenter: TPoint;
begin
  Result := CenterPoint(FEd.SecondButtonRect(96));
end;

function TEditSecondButtonTest.MainCenter: TPoint;
begin
  Result := CenterPoint(FEd.ButtonRect(96));
end;

function TEditSecondButtonTest.TextPoint: TPoint;
begin
  Result := Point(FEd.Width div 2, FEd.Height div 2);
end;

function TEditSecondButtonTest.PixelAt(const APt: TPoint; ADoubleBuffered: Boolean): TBGRAPixel;
var
  bmp: TBitmap;
  px: TBGRABitmap;
  r: TRect;
begin
  FEd.DoubleBuffered := ADoubleBuffered;
  r := Rect(0, 0, FEd.Width, FEd.Height);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(r.Right, r.Bottom);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(r);
    TEdX2(FEd).RenderTo(bmp.Canvas, r, 96);
    px := TBGRABitmap.Create(bmp);
    try
      Result := px.GetPixel(APt.X, APt.Y);
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TEditSecondButtonTest.TestTheSecondButtonIsHiddenUntilVisible;
var
  pi: PPropInfo;
begin
  Build;
  pi := GetPropInfo(FEd, 'SecondButton');
  AssertNotNull('SecondButton is published', pi);
  AssertNotNull('OnSecondButtonClick is published', GetPropInfo(FEd, 'OnSecondButtonClick'));
  AssertNotNull('DropDownMenu is published', GetPropInfo(FEd, 'DropDownMenu'));
  pi := GetPropInfo(FEd.SecondButton, 'Visible');
  AssertEquals('SecondButton.Visible: the constructor sets the declared default',
    pi^.Default, GetOrdProp(FEd.SecondButton, pi));
  AssertFalse('hidden by default', FEd.SecondButton.Visible);
  pi := GetPropInfo(FEd.SecondButton, 'Enabled');
  AssertEquals('SecondButton.Enabled: declared default', pi^.Default, GetOrdProp(FEd.SecondButton, pi));
  pi := GetPropInfo(FEd.SecondButton, 'Placement');
  AssertEquals('SecondButton.Placement: declared default', pi^.Default, GetOrdProp(FEd.SecondButton, pi));
  AssertTrue('no rect while hidden', IsRectEmpty(FEd.SecondButtonRect(96)));
  AssertEquals('nothing reserved at the left', 0, TEdX2(FEd).LeftRes(96));
  AssertEquals('the right reserve is the main button''s alone',
    FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left, TEdX2(FEd).RightRes(96));
end;

procedure TEditSecondButtonTest.TestOppositeTakesTheOtherSide;
var
  r: TRect;
begin
  Build;
  FEd.SecondButton.Visible := True;
  r := FEd.SecondButtonRect(96);
  AssertEquals('at the left edge', 0, r.Left);
  AssertEquals('the theme''s button width (18)', 18, r.Right - r.Left);
  AssertEquals('the field''s full height', FEd.ClientHeight, r.Bottom - r.Top);
  AssertEquals('the main button stays at the right edge', FEd.Width, FEd.ButtonRect(96).Right);
  AssertEquals('the left reserve is the second button', 18, TEdX2(FEd).LeftRes(96));
  AssertEquals('the text starts past it and the padding', 18 + TEdX2(FEd).PadLeft,
    TEdX2(FEd).TextStart(96));
  FEd.Spacing := 5;
  AssertEquals('Spacing on that side too', 18 + 5, TEdX2(FEd).LeftRes(96));
  FEd.SecondButton.Width := 30;
  AssertEquals('Width sets it', 30, FEd.SecondButtonRect(96).Right - FEd.SecondButtonRect(96).Left);
  AssertEquals('at 192 PPI, in logical px', 60,
    FEd.SecondButtonRect(192).Right - FEd.SecondButtonRect(192).Left);
end;

procedure TEditSecondButtonTest.TestOppositeFollowsLayout;
begin
  Build;
  FEd.SecondButton.Visible := True;
  FEd.Layout := taRightJustify;
  AssertEquals('Layout puts the main button on the left', 0, FEd.ButtonRect(96).Left);
  AssertEquals('and the second on the right', FEd.Width, FEd.SecondButtonRect(96).Right);
  AssertEquals('the right reserve is the second button', 18, TEdX2(FEd).RightRes(96));
end;

procedure TEditSecondButtonTest.TestBesideSitsBetweenTheMainButtonAndTheText;
var
  m, s: TRect;
begin
  Build;
  FEd.SecondButton.Visible := True;
  FEd.SecondButton.Placement := sbpBeside;
  m := FEd.ButtonRect(96);
  s := FEd.SecondButtonRect(96);
  AssertEquals('the main button keeps the edge', FEd.Width, m.Right);
  AssertEquals('the second ends where the main one starts', m.Left, s.Right);
  AssertEquals('nothing at the left', 0, TEdX2(FEd).LeftRes(96));
  AssertEquals('the right reserve holds both', (m.Right - m.Left) + (s.Right - s.Left),
    TEdX2(FEd).RightRes(96));
  FEd.Button.Visible := False;
  s := FEd.SecondButtonRect(96);
  AssertEquals('the main button hidden: the second takes the edge', FEd.Width, s.Right);
  FEd.Button.Visible := True;
  FEd.Layout := taRightJustify;
  m := FEd.ButtonRect(96);
  s := FEd.SecondButtonRect(96);
  AssertEquals('on the left: the main button at the edge', 0, m.Left);
  AssertEquals('and the second right of it', m.Right, s.Left);
  AssertEquals('the text starts past both', s.Right + TEdX2(FEd).PadLeft, TEdX2(FEd).TextStart(96));
end;

procedure TEditSecondButtonTest.TestEachButtonFiresItsOwnEvent;
begin
  Build;
  FEd.SecondButton.Visible := True;
  TEdX2(FEd).DoPress(SecondCenter.X, SecondCenter.Y);
  AssertEquals('the press alone does not click', 0, FSecondClicks);
  TEdX2(FEd).DoRelease(SecondCenter.X, SecondCenter.Y);
  AssertEquals('press and release on the second: OnSecondButtonClick', 1, FSecondClicks);
  AssertEquals('and not OnButtonClick', 0, FMainClicks);
  TEdX2(FEd).DoPress(MainCenter.X, MainCenter.Y);
  TEdX2(FEd).DoRelease(MainCenter.X, MainCenter.Y);
  AssertEquals('the main button: OnButtonClick', 1, FMainClicks);
  AssertEquals('only', 1, FSecondClicks);
  TEdX2(FEd).DoPress(SecondCenter.X, SecondCenter.Y);
  TEdX2(FEd).DoRelease(MainCenter.X, MainCenter.Y);
  AssertEquals('pressed on one, released on the other: no click', 1, FSecondClicks);
  AssertEquals('on either', 1, FMainClicks);
  FEd.ClickSecondButton;
  AssertEquals('ClickSecondButton', 2, FSecondClicks);
  FEd.SecondButton.Click;
  AssertEquals('SecondButton.Click', 3, FSecondClicks);
end;

procedure TEditSecondButtonTest.TestASecondButtonThatIsOffDoesNothing;
begin
  Build;
  FEd.SecondButton.Visible := True;
  FEd.SecondButton.Enabled := False;
  TEdX2(FEd).DoMove(SecondCenter.X, SecondCenter.Y);
  AssertTrue('disabled: drawn disabled', TEdX2(FEd).SecondStates = [tysDisabled]);
  TEdX2(FEd).DoPress(SecondCenter.X, SecondCenter.Y);
  TEdX2(FEd).DoRelease(SecondCenter.X, SecondCenter.Y);
  FEd.ClickSecondButton;
  AssertEquals('SecondButton.Enabled False: no click', 0, FSecondClicks);
  AssertEquals('the press stayed the button''s: no caret moved there', FEd.Text, '');
  FEd.SecondButton.Enabled := True;
  FEd.ReadOnly := True;
  FEd.ClickSecondButton;
  AssertEquals('ReadOnly: no click either', 0, FSecondClicks);
  FEd.ReadOnly := False;
  FEd.ClickSecondButton;
  AssertEquals('usable again', 1, FSecondClicks);
  FEd.SecondButton.Visible := False;
  FEd.ClickSecondButton;
  AssertEquals('hidden: no click', 1, FSecondClicks);
end;

procedure TEditSecondButtonTest.TestADropDownMenuOpensOnThePressAfterTheEvent;
var
  menu, menu2: TTyPopupMenu;
begin
  Build;
  menu := TTyPopupMenu.Create(FForm);
  menu2 := TTyPopupMenu.Create(FForm);
  FEd.DropDownMenu := menu;
  TEdX2(FEd).DoPress(MainCenter.X, MainCenter.Y);
  AssertEquals('on the press: the event, then the menu', 'main;menu;', FLog);
  AssertTrue('the main button''s menu', TEdX2(FEd).FPopped = menu);
  AssertTrue('under the main button', EqualRect(FEd.ButtonRect(96), TEdX2(FEd).FPoppedAt));
  AssertTrue('the button is not held under the open menu', TEdX2(FEd).MainStates <> [tysActive]);
  TEdX2(FEd).DoRelease(MainCenter.X, MainCenter.Y);
  AssertEquals('the release clicks nothing more', 'main;menu;', FLog);
  FLog := '';
  TEdX2(FEd).FPopped := nil;
  FEd.SecondButton.Visible := True;
  FEd.SecondButton.DropDownMenu := menu2;
  TEdX2(FEd).DoPress(SecondCenter.X, SecondCenter.Y);
  AssertEquals('the second button likewise', 'second;menu;', FLog);
  AssertTrue('its own menu', TEdX2(FEd).FPopped = menu2);
  TEdX2(FEd).DoRelease(SecondCenter.X, SecondCenter.Y);
  AssertEquals('once', 'second;menu;', FLog);
  FLog := '';
  FEd.SecondButton.DropDownMenu := nil;
  TEdX2(FEd).DoPress(SecondCenter.X, SecondCenter.Y);
  AssertEquals('no menu: the press does nothing yet', '', FLog);
  TEdX2(FEd).DoRelease(SecondCenter.X, SecondCenter.Y);
  AssertEquals('the release clicks', 'second;', FLog);
end;

procedure TEditSecondButtonTest.TestAFreedMenuIsDropped;
var
  menu, menu2: TTyPopupMenu;
begin
  Build;
  menu := TTyPopupMenu.Create(FForm);
  menu2 := TTyPopupMenu.Create(FForm);
  FEd.DropDownMenu := menu;
  FEd.SecondButton.DropDownMenu := menu2;
  menu.Free;
  AssertTrue('the main button''s menu freed: dropped', FEd.DropDownMenu = nil);
  menu2.Free;
  AssertTrue('the second''s too', FEd.SecondButton.DropDownMenu = nil);
  FEd.SecondButton.Visible := True;
  TEdX2(FEd).DoPress(SecondCenter.X, SecondCenter.Y);
  TEdX2(FEd).DoRelease(SecondCenter.X, SecondCenter.Y);
  AssertEquals('and the button clicks on the release again', 'second;', FLog);
end;

procedure TEditSecondButtonTest.TestTheSecondButtonStreams;
var
  src, dst: THolder;
  ms: TMemoryStream;
  txt: TStringStream;
  s: string;
begin
  src := THolder.Create(nil);
  dst := THolder.Create(nil);
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    src.Name := 'H';
    src.FMenu := TTyPopupMenu.Create(src);
    src.FMenu.Name := 'Menu1';
    src.FEdit := TTyEditButton.Create(src);
    src.FEdit.Name := 'Ed';
    src.FEdit.SecondButton.Visible := True;
    src.FEdit.SecondButton.Caption := 'X';
    src.FEdit.SecondButton.Hint := 'clear';
    src.FEdit.SecondButton.Placement := sbpBeside;
    src.FEdit.SecondButton.Width := 22;
    src.FEdit.SecondButton.Enabled := False;
    src.FEdit.SecondButton.Cursor := crHandPoint;
    src.FEdit.SecondButton.DropDownMenu := src.FMenu;
    src.FEdit.DropDownMenu := src.FMenu;
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    s := txt.DataString;
    AssertTrue('written as SecondButton.Visible: ' + s, Pos('SecondButton.Visible = True', s) > 0);
    AssertTrue('SecondButton.Placement', Pos('SecondButton.Placement = sbpBeside', s) > 0);
    AssertTrue('the menu by name', Pos('SecondButton.DropDownMenu = Menu1', s) > 0);
    AssertTrue('the main button''s menu', Pos(' DropDownMenu = Menu1', s) > 0);
    ms.Position := 0;
    dst.Name := 'H';
    ms.ReadComponent(dst);
    dst.FEdit := dst.FindComponent('Ed') as TTyEditButton;
    AssertNotNull('read back', dst.FEdit);
    AssertTrue('Visible', dst.FEdit.SecondButton.Visible);
    AssertEquals('Caption', 'X', dst.FEdit.SecondButton.Caption);
    AssertEquals('Hint', 'clear', dst.FEdit.SecondButton.Hint);
    AssertTrue('Placement', dst.FEdit.SecondButton.Placement = sbpBeside);
    AssertEquals('Width', 22, dst.FEdit.SecondButton.Width);
    AssertFalse('Enabled', dst.FEdit.SecondButton.Enabled);
    AssertTrue('Cursor', dst.FEdit.SecondButton.Cursor = crHandPoint);
    AssertTrue('the menu reference is fixed up',
      dst.FEdit.SecondButton.DropDownMenu = dst.FindComponent('Menu1'));
    AssertTrue('and the main one''s', dst.FEdit.DropDownMenu = dst.FindComponent('Menu1'));
    { Assign copies it whole; a fresh one writes nothing of it. }
    dst.FEdit.SecondButton.Visible := False;
    dst.FEdit.SecondButton := src.FEdit.SecondButton;
    AssertTrue('Assign: Visible', dst.FEdit.SecondButton.Visible);
    AssertEquals('Assign: Width', 22, dst.FEdit.SecondButton.Width);
    src.FEdit.Free;
    src.FEdit := TTyEditButton.Create(src);
    src.FEdit.Name := 'Ed';
    ms.Clear;
    txt.Size := 0;
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    AssertEquals('a fresh one writes no SecondButton line: ' + txt.DataString, 0,
      Pos('SecondButton', txt.DataString));
  finally
    txt.Free;
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

procedure TEditSecondButtonTest.TestTheHintOverTheSecondButton;
var
  info: THintInfo;
  msg: TLMessage;

  function HintAt(const APt: TPoint): string;
  begin
    info := Default(THintInfo);
    info.HintControl := FEd;
    info.CursorPos := APt;
    info.HintStr := FEd.Hint;
    msg := Default(TLMessage);
    msg.Msg := CM_HINTSHOW;
    msg.LParam := LPARAM(@info);
    FEd.Dispatch(msg);
    Result := info.HintStr;
  end;

begin
  Build;
  FEd.SecondButton.Visible := True;
  FEd.Hint := 'the field';
  FEd.ButtonHint := 'pick';
  FEd.SecondButton.Hint := 'Clear|Clear the field';
  AssertEquals('over the second: its own hint, the short part', 'Clear', HintAt(SecondCenter));
  AssertTrue('the rectangle is the second button', EqualRect(info.CursorRect, FEd.SecondButtonRect(96)));
  AssertEquals('over the main: ButtonHint', 'pick', HintAt(MainCenter));
  AssertEquals('over the text: the control''s', 'the field', HintAt(TextPoint));
  AssertTrue('between the two buttons',
    EqualRect(info.CursorRect, Rect(FEd.SecondButtonRect(96).Right, 0, FEd.ButtonRect(96).Left,
      FEd.ClientHeight)));
  FEd.ButtonHint := '';
  AssertEquals('only the second has one: still shown over it', 'Clear', HintAt(SecondCenter));
  AssertEquals('and the control''s over the main button', 'the field', HintAt(MainCenter));
end;

procedure TEditSecondButtonTest.TestTheCursorOverTheSecondButton;
begin
  Build;
  FEd.SecondButton.Visible := True;
  FEd.SecondButton.Cursor := crHandPoint;
  TEdX2(FEd).DoMove(SecondCenter.X, SecondCenter.Y);
  AssertTrue('SecondButton.Cursor over the second', FEd.Cursor = crHandPoint);
  TEdX2(FEd).DoMove(MainCenter.X, MainCenter.Y);
  AssertTrue('the main button''s (crDefault: the arrow) over the main', FEd.Cursor = crArrow);
  TEdX2(FEd).DoMove(TextPoint.X, TextPoint.Y);
  AssertTrue('the I-beam over the text', FEd.Cursor = crIBeam);
  FEd.SecondButton.Cursor := crDefault;
  TEdX2(FEd).DoMove(SecondCenter.X, SecondCenter.Y);
  AssertTrue('crDefault: the arrow', FEd.Cursor = crArrow);
end;

procedure TEditSecondButtonTest.TestTheSecondButtonTakesTheEditsImages;
var
  coll: TTyImageCollection;
  m: TBGRABitmap;
  list: TTyVirtualImageList;
  w: Integer;
begin
  Build;
  coll := TTyImageCollection.Create(FForm);
  m := TBGRABitmap.Create(32, 32, BGRA(255, 0, 255));
  try
    coll.AddBitmap('open', m);
    coll.AddBitmap('clear', m);
  finally
    m.Free;
  end;
  list := TTyVirtualImageList.Create(FForm);
  list.Collection := coll;
  list.Names.Add('open');
  list.Names.Add('clear');
  FEd.SecondButton.Visible := True;
  FEd.SecondButton.ImageIndex := 1;
  AssertEquals('no list yet: the index is kept', 1, FEd.SecondButton.ImageIndex);
  FEd.Images := list;
  AssertEquals('the edit''s list reaches the second button: the index becomes its name',
    'clear', FEd.SecondButton.ImageName);
  w := FEd.SecondButtonRect(96).Right - FEd.SecondButtonRect(96).Left;
  AssertEquals('an icon: as wide as it with the padding both sides', 16 + 2 * 6, w);
  FEd.Images := nil;
  AssertEquals('the list gone: the theme''s width again', 18,
    FEd.SecondButtonRect(96).Right - FEd.SecondButtonRect(96).Left);
  FEd.Images := list;
  list.Free;
  AssertTrue('a freed list is dropped by both', FEd.Images = nil);
  AssertEquals('and the second button draws no icon', 18,
    FEd.SecondButtonRect(96).Right - FEd.SecondButtonRect(96).Left);
end;

procedure TEditSecondButtonTest.TestTheSecondButtonLightsOnItsOwn;
var
  db: Boolean;
  ps, pm: TPoint;
  c: TBGRAPixel;
  tag: string;
begin
  Build;
  FEd.ButtonCaption := ' ';
  FEd.SecondButton.Caption := ' ';
  FEd.SecondButton.Visible := True;
  ps := Point(FEd.SecondButtonRect(96).Left + 3, 4);
  pm := Point(FEd.ButtonRect(96).Left + 3, 4);
  for db := False to True do
  begin
    tag := Format('DoubleBuffered=%s: ', [BoolToStr(db, True)]);
    TEdX2(FEd).DoLeave;
    c := PixelAt(ps, db);
    AssertTrue(tag + 'the second at rest: TyButton''s face (green) ' + PxStr(c), IsColor(c, 0, 255, 0));
    TEdX2(FEd).DoMove(SecondCenter.X, SecondCenter.Y);
    c := PixelAt(ps, db);
    AssertTrue(tag + 'hovered: red ' + PxStr(c), IsColor(c, 255, 0, 0));
    c := PixelAt(pm, db);
    AssertTrue(tag + 'the main button stays at rest ' + PxStr(c), IsColor(c, 0, 255, 0));
    TEdX2(FEd).DoPress(SecondCenter.X, SecondCenter.Y);
    c := PixelAt(ps, db);
    AssertTrue(tag + 'pressed: blue ' + PxStr(c), IsColor(c, 0, 0, 255));
    c := PixelAt(pm, db);
    AssertTrue(tag + 'the main button is not pressed ' + PxStr(c), IsColor(c, 0, 255, 0));
    TEdX2(FEd).DoMove(MainCenter.X, MainCenter.Y, [ssLeft]);
    c := PixelAt(pm, db);
    AssertTrue(tag + 'dragged onto the main one: it does not light ' + PxStr(c), IsColor(c, 0, 255, 0));
    TEdX2(FEd).DoRelease(MainCenter.X, MainCenter.Y);
    FEd.SecondButton.Enabled := False;
    c := PixelAt(ps, db);
    AssertTrue(tag + 'disabled: yellow ' + PxStr(c), IsColor(c, 255, 255, 0));
    c := PixelAt(pm, db);
    AssertTrue(tag + 'the main button is not ' + PxStr(c), IsColor(c, 0, 255, 0));
    FEd.SecondButton.Enabled := True;
    c := PixelAt(Point(0, FEd.Height div 2), db);
    AssertTrue(tag + 'the left border is not painted over ' + PxStr(c), IsColor(c, 128, 128, 128));
  end;
end;

procedure TEditSecondButtonTest.TestAComboEditKeepsThePaddingBesideASecondButton;
var
  ce: TComboX2;
  zone: Integer;
begin
  ce := TComboX2.Create(nil);
  try
    ce.Font.PixelsPerInch := 96;
    ce.SetBounds(0, 0, 200, 28);
    zone := ce.ButtonRect(96).Right - ce.ButtonRect(96).Left;
    AssertEquals('the chevron alone is the inset: the text runs to it', zone, ce.RightInset(96));
    ce.Second.Visible := True;
    ce.Second.Placement := sbpBeside;
    AssertEquals('a second button beside it is a plain button: the padding beside it',
      zone + (ce.SecondButtonRect(96).Right - ce.SecondButtonRect(96).Left) + ce.PadRight,
      ce.RightInset(96));
    ce.Second.Placement := sbpOpposite;
    AssertEquals('opposite: the chevron''s side is the inset again', zone, ce.RightInset(96));
  finally
    ce.Free;
  end;
end;

initialization
  RegisterClasses([TTyEditButton, TTyPopupMenu]);
  RegisterTest(TEditSecondButtonTest);

end.
