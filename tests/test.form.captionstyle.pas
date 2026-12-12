unit test.form.captionstyle;
{$mode objfpc}{$H+}
{ #485: the title bar shows its form's Caption (ParentCaption, LCL's ParentFont idiom) and
  follows it at run time; a bar with a Caption of its own keeps it, as every form saved so far
  has one. #486: TTyForm's BorderStyle is VCL's -- bsSingle / bsDialog / tool windows decide
  what the chrome offers -- instead of being thrown away; bsNone, what every form streamed so
  far, changes nothing. }
interface
uses
  {$IFDEF LCLWin32}Windows,{$ENDIF}   // first: its TBitmap and Rect must not shadow Graphics' and Types'
  Classes, SysUtils, Types, Controls, Graphics, Forms, LCLType, LMessages, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Form, tyControls.WindowEffects, tyControls.SizeBox, tyControls.Controller,
  tyControls.Design.FormTemplate;

type
  TTitleBarParentCaptionTest = class(TTestCase)
  published
    procedure TestNewBarShowsTheFormsCaption;
    procedure TestFormCaptionChangeIsFollowed;
    procedure TestOwnCaptionWins;
    procedure TestParentCaptionBackOn;
    procedure TestEmptyOwnCaptionNeedsTheSwitch;
    procedure TestUnassociatedBarShowsItsOwn;
    procedure TestStreamingKeepsOldFormsAsTheyWere;
    procedure TestStreamingOfTheSwitch;
    procedure TestBarRepaintsOnFormCaption;
    procedure TestTitleIsDrawn;
    procedure TestTemplateFormFollowsItsCaption;
  end;

  TFormBorderStyleMapTest = class(TTestCase)
  published
    procedure TestNoneChangesNothing;
    procedure TestSingleIsFixed;
    procedure TestDialogHasCloseOnly;
    procedure TestToolWindows;
    procedure TestBackToNoneRestores;
    procedure TestWindowStaysBorderless;
    procedure TestStreamedStyleReadsBack;
    procedure TestSizeGripFollowsTheStyle;
    procedure TestSingleKeepsMaximize;
    procedure TestMaximizedAtShowWhateverTheStyle;
    {$IFDEF LCLWin32}
    procedure TestDialogHasNoSizingFrame;
    procedure TestNoMinimizeBoxWithoutMinimize;
    {$ENDIF}
  end;

implementation

type
  { The class File > New makes: the template's two components as published fields. }
  TTemplateCaptionForm = class(TTyForm)
  published
    TyTitleBar1: TTyTitleBar;
    TyStyleController1: TTyStyleController;
  end;

  TFormCrack = class(TTyForm);

  TCountingBar = class(TTyTitleBar)
  public
    Invalidates: Integer;
    procedure Invalidate; override;
    procedure Shoot(ACanvas: TCanvas; const ARect: TRect);
  end;

procedure TCountingBar.Invalidate;
begin
  Inc(Invalidates);
  inherited Invalidate;
end;

procedure TCountingBar.Shoot(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

function NewForm: TTyForm;
begin
  Forms.Application.Initialize;
  Result := TTyForm.CreateNew(nil);
end;

function AddBar(AForm: TTyForm): TTyTitleBar;
begin
  Result := TTyTitleBar.Create(AForm);
  Result.Parent := AForm;
  AForm.TitleBar := Result;
end;

{ ---- #485 ---- }

procedure TTitleBarParentCaptionTest.TestNewBarShowsTheFormsCaption;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    f.Caption := 'Document 1';
    b := AddBar(f);
    AssertTrue('follows the form by default', b.ParentCaption);
    AssertEquals('the form''s caption', 'Document 1', b.Caption);
  finally
    f.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestFormCaptionChangeIsFollowed;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    f.Caption := 'Saved - Document 1';
    AssertEquals('a run-time change shows', 'Saved - Document 1', b.Caption);
  finally
    f.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestOwnCaptionWins;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    b.Caption := 'My App';
    AssertFalse('a caption of its own switches the parent off', b.ParentCaption);
    f.Caption := 'Taskbar text';
    AssertEquals('keeps its own', 'My App', b.Caption);
    b.Caption := 'Taskbar text';
    AssertFalse('equal to the form''s is still its own', b.ParentCaption);
  finally
    f.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestParentCaptionBackOn;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    b.Caption := 'Own';
    f.Caption := 'Form';
    b.ParentCaption := True;
    AssertEquals('the form''s again', 'Form', b.Caption);
  finally
    f.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestEmptyOwnCaptionNeedsTheSwitch;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    f.Caption := 'Form';
    b := AddBar(f);
    b.ParentCaption := False;
    AssertEquals('no title', '', b.Caption);
    b.ParentCaption := True;
    b.Caption := '';
    AssertFalse('an empty caption set here is its own too', b.ParentCaption);
    AssertEquals('still no title', '', b.Caption);
  finally
    f.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestUnassociatedBarShowsItsOwn;
var
  b: TTyTitleBar;
begin
  b := TTyTitleBar.Create(nil);
  try
    AssertEquals('no form: empty', '', b.Caption);
    b.Caption := 'Standalone';
    AssertEquals('its own', 'Standalone', b.Caption);
  finally
    b.Free;
  end;
end;

function BarText(ABar: TComponent): string;
var
  bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(ABar);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    bin.Free;
    txt.Free;
  end;
end;

procedure ReadBar(const AText: string; ABar: TComponent);
var
  bin, txt: TStringStream;
begin
  txt := TStringStream.Create(AText);
  bin := TStringStream.Create('');
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(ABar);
  finally
    bin.Free;
    txt.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestStreamingKeepsOldFormsAsTheyWere;
var
  b: TTyTitleBar;
begin
  b := TTyTitleBar.Create(nil);
  try
    // what every bar saved before the switch looks like: a Caption, no ParentCaption
    ReadBar('object TyTitleBar1: TTyTitleBar' + LineEnding +
      '  Caption = ''Old title''' + LineEnding + 'end' + LineEnding, b);
    AssertFalse('read back as its own', b.ParentCaption);
    AssertEquals('the old title', 'Old title', b.Caption);
    // and it is written back the same: no ParentCaption line
    AssertTrue('Caption written', Pos('Caption = ''Old title''', BarText(b)) > 0);
    AssertEquals('no new line in the form file', 0, Pos('ParentCaption', BarText(b)));
  finally
    b.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestStreamingOfTheSwitch;
var
  b, c: TTyTitleBar;
  t: string;
begin
  b := TTyTitleBar.Create(nil);
  c := TTyTitleBar.Create(nil);
  try
    b.Name := 'Bar';
    t := BarText(b);
    // (the caption buttons are written too, and their class name holds 'Caption')
    AssertEquals('following the form: no Caption written', 0, Pos('  Caption = ', t));
    AssertEquals('nor the switch', 0, Pos('ParentCaption', t));
    b.ParentCaption := False;     // an empty title of its own
    t := BarText(b);
    AssertTrue('the switch is written when no caption can say it', Pos('ParentCaption = False', t) > 0);
    // read back as a form file has it (the bar's own caption buttons are not in a form file)
    ReadBar('object Bar: TTyTitleBar' + LineEnding + '  ParentCaption = False' + LineEnding
      + 'end' + LineEnding, c);
    AssertFalse('and read back', c.ParentCaption);
    AssertEquals('empty', '', c.Caption);
  finally
    b.Free;
    c.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestBarRepaintsOnFormCaption;
var
  f: TTyForm;
  b: TCountingBar;
  n: Integer;
begin
  f := NewForm;
  try
    b := TCountingBar.Create(f);
    b.Parent := f;
    f.TitleBar := b;
    n := b.Invalidates;
    f.Caption := 'Changed';
    AssertTrue('the bar repaints', b.Invalidates > n);
    b.Caption := 'Own';
    n := b.Invalidates;
    f.Caption := 'Changed again';
    AssertEquals('a bar with its own caption does not', n, b.Invalidates);
  finally
    f.Free;
  end;
end;

function InkCount(ABar: TCountingBar): Integer;
var
  bmp: Graphics.TBitmap;
  img: TBGRABitmap;
  x, y: Integer;
  ground: TBGRAPixel;
begin
  bmp := Graphics.TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(400, 32);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, 400, 32);
    ABar.Shoot(bmp.Canvas, Rect(0, 0, 400, 32));
    img := TBGRABitmap.Create(bmp);
    try
      Result := 0;
      ground := img.GetPixel(250, 2);
      // the text zone, left of the caption buttons
      for y := 4 to 27 do
        for x := 8 to 240 do
          if (Abs(img.GetPixel(x, y).red - ground.red) > 60) then Inc(Result);
    finally
      img.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestTitleIsDrawn;
var
  f: TTyForm;
  b: TCountingBar;
begin
  f := NewForm;
  try
    b := TCountingBar.Create(f);
    b.Parent := f;
    b.SetBounds(0, 0, 400, 32);
    f.TitleBar := b;
    f.Caption := '';
    AssertEquals('no caption, no ink', 0, InkCount(b));
    f.Caption := 'WWWWWWWW';
    AssertTrue('the form''s caption is drawn', InkCount(b) > 20);
  finally
    f.Free;
  end;
end;

procedure TTitleBarParentCaptionTest.TestTemplateFormFollowsItsCaption;
var
  withCtl: Boolean;
  f: TTemplateCaptionForm;
  txt, bin: TStringStream;
begin
  { What File > New writes: a form whose bar must show the form's Caption and follow it -- the
    template used to write the bar a Caption of its own, which turns ParentCaption off. }
  RegisterClass(TTyTitleBar);
  RegisterClass(TTyStyleController);
  for withCtl := False to True do
  begin
    f := TTemplateCaptionForm.CreateNew(nil);
    txt := TStringStream.Create(TyFormTemplateLfm('TemplateCaptionForm', withCtl));
    bin := TStringStream.Create('');
    try
      ObjectTextToBinary(txt, bin);
      bin.Position := 0;
      bin.ReadComponent(f);
      AssertNotNull('the bar streamed', f.TyTitleBar1);
      AssertTrue('the bar follows the form', f.TyTitleBar1.ParentCaption);
      AssertEquals('it shows the form''s caption', 'TemplateCaptionForm', f.TyTitleBar1.Caption);
      f.Caption := 'Renamed';
      AssertEquals('and follows it', 'Renamed', f.TyTitleBar1.Caption);
    finally
      bin.Free;
      txt.Free;
      f.Free;
    end;
  end;
end;

{ ---- #486 ---- }

procedure TFormBorderStyleMapTest.TestNoneChangesNothing;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    AssertTrue('bsNone by default', f.BorderStyle = bsNone);
    AssertTrue('resizable', f.ResizableInForce);
    AssertTrue('all icons', f.BorderIconsInForce = f.BorderIcons);
    AssertTrue('min, max and close offered', b.OfferedButtons = [cbfMinimize, cbfMaximize, cbfClose]);
    f.BorderStyle := bsSizeable;
    AssertTrue('bsSizeable is the same', f.ResizableInForce and f.CanMaximize);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestSingleIsFixed;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    f.BorderStyle := bsSingle;
    AssertTrue('reads back', f.BorderStyle = bsSingle);
    AssertFalse('not resizable by its edges', f.ResizableInForce);
    AssertTrue('Resizable itself untouched', f.Resizable);
    // review of #486: VCL's bsSingle keeps the maximize box (TestSingleKeepsMaximize)
    AssertTrue('it maximizes', f.CanMaximize);
    AssertTrue('all three buttons', b.OfferedButtons = [cbfMinimize, cbfMaximize, cbfClose]);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestDialogHasCloseOnly;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    f.BorderStyle := bsDialog;
    AssertFalse('not resizable', f.ResizableInForce);
    AssertTrue('no min / max', f.BorderIconsInForce = [biSystemMenu]);
    AssertTrue('BorderIcons itself untouched', biMaximize in f.BorderIcons);
    AssertTrue('close only', b.OfferedButtons = [cbfClose]);
    AssertFalse('no maximize', f.CanMaximize);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestToolWindows;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    f.BorderStyle := bsToolWindow;
    AssertFalse('tool window: fixed', f.ResizableInForce);
    AssertTrue('tool window: close only', b.OfferedButtons = [cbfClose]);
    f.BorderStyle := bsSizeToolWin;
    AssertTrue('sizeable tool window: resizable', f.ResizableInForce);
    AssertTrue('sizeable tool window: close only', b.OfferedButtons = [cbfClose]);
    AssertFalse('and no maximize', f.CanMaximize);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestBackToNoneRestores;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  f := NewForm;
  try
    b := AddBar(f);
    f.BorderStyle := bsDialog;
    f.BorderStyle := bsNone;
    AssertTrue('resizable again', f.ResizableInForce);
    AssertTrue('all buttons again', b.OfferedButtons = [cbfMinimize, cbfMaximize, cbfClose]);
    f.Resizable := False;
    f.BorderStyle := bsSizeToolWin;
    AssertFalse('Resizable still counts', f.ResizableInForce);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestWindowStaysBorderless;
var
  f: TTyForm;
begin
  f := NewForm;
  try
    f.BorderStyle := bsSizeable;
    AssertTrue('the style asked for', f.BorderStyle = bsSizeable);
    AssertTrue('the window''s own stays bsNone', TCustomForm(f).BorderStyle = bsNone);
    f.BorderStyle := bsDialog;
    AssertTrue('still bsNone underneath', TCustomForm(f).BorderStyle = bsNone);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestStreamedStyleReadsBack;
var
  f, g: TTyForm;
  bin: TMemoryStream;
  txt: TMemoryStream;
  s: string;
begin
  f := NewForm;
  g := NewForm;
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    f.Name := 'Probe';
    bin.WriteComponent(f);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(s, PChar(txt.Memory), txt.Size);
    AssertEquals('bsNone is not written', 0, Pos('BorderStyle', s));
    bin.Clear;
    txt.Clear;
    f.BorderStyle := bsDialog;
    bin.WriteComponent(f);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(s, PChar(txt.Memory), txt.Size);
    AssertTrue('bsDialog is written', Pos('BorderStyle = bsDialog', s) > 0);
    AssertEquals('Resizable is not', 0, Pos('Resizable', s));
    bin.Position := 0;
    bin.ReadComponent(g);
    AssertTrue('read back', g.BorderStyle = bsDialog);
    AssertFalse('and in force', g.ResizableInForce);
  finally
    bin.Free;
    txt.Free;
    g.Free;
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestSizeGripFollowsTheStyle;
var
  f: TTyForm;
  g: TTySizeBox;
begin
  f := NewForm;
  try
    g := TTySizeBox.Create(f);
    g.Parent := f;
    AssertTrue('a sizeable form: the grip resizes', g.GripActive);
    f.BorderStyle := bsDialog;
    AssertFalse('a dialog: the grip does nothing', g.GripActive);
    f.BorderStyle := bsSingle;
    AssertFalse('bsSingle: nothing either', g.GripActive);
    f.BorderStyle := bsSizeToolWin;
    AssertTrue('a sizeable tool window: it resizes', g.GripActive);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestSingleKeepsMaximize;
var
  f: TTyForm;
  b: TTyTitleBar;
begin
  { VCL: bsSingle is a fixed frame, but the maximize box follows BorderIcons. }
  f := NewForm;
  try
    b := AddBar(f);
    f.BorderStyle := bsSingle;
    AssertFalse('not resizable by its edges', f.ResizableInForce);
    AssertTrue('but it can be maximized', f.CanMaximize);
    AssertTrue('min, max and close offered', b.OfferedButtons = [cbfMinimize, cbfMaximize, cbfClose]);
    f.BorderIcons := [biSystemMenu, biMinimize];
    AssertFalse('without biMaximize, not', f.CanMaximize);
    AssertTrue('min and close', b.OfferedButtons = [cbfMinimize, cbfClose]);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestMaximizedAtShowWhateverTheStyle;
var
  s: TFormBorderStyle;
  f: TTyForm;
begin
  { VCL's SetWindowState maximizes whatever the border style: a WindowState = wsMaximized that
    reaches the first show is the engine's maximize for every style (a Resizable False form
    stays as it always did: it cannot maximize). }
  for s := Low(TFormBorderStyle) to High(TFormBorderStyle) do
  begin
    f := NewForm;
    try
      AddBar(f);
      f.SetBounds(100, 100, 400, 300);
      f.BorderStyle := s;
      f.WindowState := wsMaximized;
      TFormCrack(f).AdoptInitialWindowState;
      AssertTrue('maximized at the show, style ' + IntToStr(Ord(s)),
        (TFormCrack(f).FEngine <> nil) and TFormCrack(f).FEngine.Maximized);
    finally
      f.Free;
    end;
  end;
  f := NewForm;
  try
    AddBar(f);
    f.Resizable := False;
    f.WindowState := wsMaximized;
    TFormCrack(f).AdoptInitialWindowState;
    AssertFalse('Resizable False: not maximized', TFormCrack(f).FEngine.Maximized);
  finally
    f.Free;
  end;
end;

{$IFDEF LCLWin32}
procedure TFormBorderStyleMapTest.TestNoMinimizeBoxWithoutMinimize;
var
  f: TTyForm;

  function MinBox: Boolean;
  begin
    Result := (GetWindowLongPtrW(f.Handle, GWL_STYLE) and WS_MINIMIZEBOX) <> 0;
  end;

begin
  { LCL keeps WS_MINIMIZEBOX from the raw BorderIcons, so Windows (Win+Down, the taskbar) could
    still minimize a window that offers no minimize button. }
  f := NewForm;
  try
    f.HandleNeeded;
    f.BorderStyle := bsSizeable;
    AssertTrue('a normal form can be minimized', MinBox);
    f.BorderStyle := bsDialog;
    AssertFalse('a dialog cannot', MinBox);
    f.BorderStyle := bsSizeToolWin;
    AssertFalse('nor a tool window', MinBox);
    f.BorderStyle := bsSingle;
    AssertTrue('bsSingle can', MinBox);
    f.BorderIcons := [biSystemMenu];
    AssertFalse('nor without biMinimize', MinBox);
  finally
    f.Free;
  end;
end;

procedure TFormBorderStyleMapTest.TestDialogHasNoSizingFrame;
var
  f: TTyForm;
begin
  f := NewForm;
  try
    f.HandleNeeded;
    f.BorderStyle := bsSizeable;         // applies the frame now, as at the first show
    AssertTrue('a sizeable TTyForm has a sizing frame', TyWindowResizable(f));
    f.BorderStyle := bsDialog;
    AssertFalse('a dialog has none', TyWindowResizable(f));
    f.BorderStyle := bsNone;
    AssertTrue('back again', TyWindowResizable(f));
  finally
    f.Free;
  end;
end;
{$ENDIF}

initialization
  RegisterTest(TTitleBarParentCaptionTest);
  RegisterTest(TFormBorderStyleMapTest);
end.
