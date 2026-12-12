unit tyControls.SearchBox;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, ExtCtrls, LCLType, LMessages,
  tyControls.Types, tyControls.Painter, tyControls.Edit, tyControls.EditButton;

type
  { What the search box's button shows, VCL's TSearchBoxIndicator: a magnifier (text search;
    Enter searches too) or a microphone (voice search; only the button does). }
  TTySearchBoxIndicator = (sbiText, sbiAudio);

  { #435. A search field -- VCL's TSearchBox: an edit button (TTyCustomEditButton) whose button
    shows SearchIndicator's picture and fires OnInvokeSearch, as Enter does with sbiText.

    Beyond VCL's: SearchDelay > 0 searches while the user types -- OnInvokeSearch once the
    typing has paused that many ms (a write from code does not start it); a clear button beside
    the search button while there is text (ShowClearButton), which empties the field as the
    user's edit (OnChange, Modified, one undo step), gives it the focus and searches; and a
    placeholder, TextHint, that reads "Search" in the running language until it is set.

    The buttons are the edit button's: drawn in the frame, flat at rest by default; Images /
    ImageName / ImageIndex put a picture of the program's on the search button instead. The
    clear button is the edit button's second button, beside the main one (SecondButton is not
    published here). Theme: 'TyEdit' and 'TyButton', as the edit button; no keys of its own. }
  TTyCustomSearchBox = class(TTyCustomEditButton)
  private
    FSearchIndicator: TTySearchBoxIndicator;
    FSearchDelay: Integer;
    FShowClearButton: Boolean;
    FClearShown: Boolean;
    FSearchPending: Boolean;
    FSearchTimer: TTimer;
    FOnInvokeSearch: TNotifyEvent;
    procedure SetSearchIndicator(AValue: TTySearchBoxIndicator);
    procedure SetSearchDelay(AValue: Integer);
    procedure SetShowClearButton(AValue: Boolean);
    procedure UpdateClearShown;
    procedure CancelPendingSearch;
    function TextHintStored: Boolean;
    procedure ReadTextHintEmpty(Reader: TReader);
    procedure WriteTextHintEmpty(Writer: TWriter);
    procedure CMWantSpecialKey(var Message: TLMKey); message CM_WANTSPECIALKEY;
  protected
    { Whether there is a text search for Enter to invoke. }
    function SearchesOnEnter: Boolean; virtual;
    { A TextHint cleared in the designer stays cleared: an empty string is not written to a
      form, and the constructor would put "Search" back. }
    procedure DefineProperties(Filer: TFiler); override;
    function ButtonContentWidth(APPI: Integer): Integer; override;
    procedure PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor); override;
    { The search button: OnButtonClick, then the search. }
    procedure ButtonClick; override;
    { The clear button: there while ShowClearButton and the field holds text. }
    function SecondButtonShown: Boolean; override;
    function SecondButtonContentWidth(APPI: Integer): Integer; override;
    procedure PaintSecondButtonContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AInk: TTyColor); override;
    { The clear button: empties the field as the user's edit, focuses it, searches. }
    procedure SecondButtonClick; override;
    { The clear button follows the text; a user's edit starts the SearchDelay wait. }
    procedure EditChange; override;
    { Enter (no modifier) searches with sbiText, after the edit's own handling (OnKeyDown,
      EditingDone); a handler that zeroes Key keeps it from searching. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Fires OnInvokeSearch, and drops a search the SearchDelay wait still owes. Not while the
      form is read, torn down or designed. }
    procedure InvokeSearch; virtual;
    { The SearchDelay wait is over (the timer). }
    procedure SearchTimerFired(Sender: TObject);
    { A search the SearchDelay wait owes. The timer runs only on a control with a window. }
    property SearchPending: Boolean read FSearchPending;
    property SearchIndicator: TTySearchBoxIndicator read FSearchIndicator write SetSearchIndicator
      default sbiText;
    { ms of typing pause before OnInvokeSearch fires on its own; 0 = only Enter and the button. }
    property SearchDelay: Integer read FSearchDelay write SetSearchDelay default 0;
    property ShowClearButton: Boolean read FShowClearButton write SetShowClearButton default True;
    property OnInvokeSearch: TNotifyEvent read FOnInvokeSearch write FOnInvokeSearch;
    { "Search" (rsTySearchBoxHint) in the running language until set; only a changed one is
      written to the form. }
    property TextHint stored TextHintStored;
    { The buttons at rest on the field's ground, as a search box's glyph is. }
    property Flat default True;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  { TTySearchBox publishes TTyCustomSearchBox's properties; everything lives in TTyCustomSearchBox. }
  TTySearchBox = class(TTyCustomSearchBox)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property AutoSize;
    property BorderWidth;
    property DragMode;
    property DragKind;
    property DragCursor;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnShowHint;
    property PopupMenu;
    property Constraints;
    property BorderSpacing;
    property ParentShowHint;
    property Action;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property OnEditingDone;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Text;
    property ReadOnly;
    property MaxLength;
    property HideSelection;
    property AutoSelect;
    property TextHint;
    property Alignment;
    property CharCase;
    property Align;
    property Anchors;
    property OnChange;
    property ButtonCursor;
    property ButtonHint;
    property ButtonWidth;
    property Flat;
    property Images;
    property ImageName;
    property ImageIndex;
    property Layout;
    property Spacing;
    property SearchDelay;
    property SearchIndicator;
    property ShowClearButton;
    property OnInvokeSearch;
  end;

implementation

uses
  tyControls.StrConsts;

constructor TTyCustomSearchBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSearchIndicator := sbiText;
  FSearchDelay := 0;
  FShowClearButton := True;
  Flat := True;
  SecondButton.Placement := sbpBeside;   // the clear button between the text and the search button
  SecondButton.Hint := rsTySearchBoxClear;
  TextHint := rsTySearchBoxHint;
end;

destructor TTyCustomSearchBox.Destroy;
begin
  FreeAndNil(FSearchTimer);   // first: its OnTimer must never fire into a half-freed control
  inherited Destroy;
end;

function TTyCustomSearchBox.TextHintStored: Boolean;
begin
  Result := TextHint <> rsTySearchBoxHint;
end;

procedure TTyCustomSearchBox.ReadTextHintEmpty(Reader: TReader);
begin
  if Reader.ReadBoolean then TextHint := '';
end;

procedure TTyCustomSearchBox.WriteTextHintEmpty(Writer: TWriter);
begin
  Writer.WriteBoolean(True);
end;

procedure TTyCustomSearchBox.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  Filer.DefineProperty('TextHintEmpty', @ReadTextHintEmpty, @WriteTextHintEmpty, TextHint = '');
end;

procedure TTyCustomSearchBox.SetSearchIndicator(AValue: TTySearchBoxIndicator);
begin
  if FSearchIndicator = AValue then Exit;
  FSearchIndicator := AValue;
  Invalidate;
end;

procedure TTyCustomSearchBox.SetSearchDelay(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FSearchDelay = AValue then Exit;
  FSearchDelay := AValue;
  if AValue = 0 then CancelPendingSearch;
end;

procedure TTyCustomSearchBox.SetShowClearButton(AValue: Boolean);
begin
  if FShowClearButton = AValue then Exit;
  FShowClearButton := AValue;
  UpdateClearShown;
end;

procedure TTyCustomSearchBox.UpdateClearShown;
begin
  if SecondButtonShown = FClearShown then Exit;
  FClearShown := SecondButtonShown;
  ReservesChanged;
end;

procedure TTyCustomSearchBox.CancelPendingSearch;
begin
  FSearchPending := False;
  if FSearchTimer <> nil then FSearchTimer.Enabled := False;
end;

function TTyCustomSearchBox.SearchesOnEnter: Boolean;
begin
  Result := (FSearchIndicator = sbiText) and IsEnabled and Assigned(FOnInvokeSearch);
end;

procedure TTyCustomSearchBox.CMWantSpecialKey(var Message: TLMKey);
begin
  if (Message.CharCode = VK_RETURN) and SearchesOnEnter then
  begin
    Message.Result := 1;
    Exit;
  end;
  inherited;
end;

function TTyCustomSearchBox.ButtonContentWidth(APPI: Integer): Integer;
begin
  if HasOwnButtonContent then
    Result := inherited ButtonContentWidth(APPI)
  else
    Result := MulDiv(TyEditButtonIconSize, APPI, 96);
end;

procedure TTyCustomSearchBox.PaintButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
begin
  if HasOwnButtonContent then
    inherited PaintButtonContent(APainter, ARect, AStyle, AInk)
  else if FSearchIndicator = sbiAudio then
    TyDrawEditButtonIcon(APainter, ARect, ebiMicrophone, AInk)
  else
    TyDrawEditButtonIcon(APainter, ARect, ebiSearch, AInk);
end;

procedure TTyCustomSearchBox.ButtonClick;
begin
  inherited ButtonClick;
  if csDestroying in ComponentState then Exit;
  InvokeSearch;
end;

function TTyCustomSearchBox.SecondButtonShown: Boolean;
begin
  Result := FShowClearButton and (Text <> '');
end;

function TTyCustomSearchBox.SecondButtonContentWidth(APPI: Integer): Integer;
begin
  { The cross is a little smaller than the search icon: as wide as the theme's button. }
  if HasOwnSecondButtonContent then
    Result := inherited SecondButtonContentWidth(APPI)
  else
    Result := 0;
end;

procedure TTyCustomSearchBox.PaintSecondButtonContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AInk: TTyColor);
begin
  if HasOwnSecondButtonContent then
    inherited PaintSecondButtonContent(APainter, ARect, AStyle, AInk)
  else
    TyDrawEditButtonIcon(APainter, ARect, ebiClear, AInk);
end;

procedure TTyCustomSearchBox.SecondButtonClick;
begin
  inherited SecondButtonClick;
  if csDestroying in ComponentState then Exit;
  { As the user's edit -- an undo step, Modified, OnChange -- since it is the user's click. }
  SetTextInternal('', False);
  try
    if CanFocus then SetFocus;
  except
    // headless / not yet parented: no focus to give
  end;
  InvokeSearch;
end;

procedure TTyCustomSearchBox.EditChange;
begin
  inherited EditChange;
  UpdateClearShown;
  if (FSearchDelay > 0) and (not ChangeIsByCode)
     and (ComponentState * [csLoading, csDestroying, csDesigning] = []) then
  begin
    FSearchPending := True;
    { The timer runs on a control with a window only, the rule the caret blink keeps: one
      without (a headless test) says so through SearchPending. }
    if HandleAllocated then
    begin
      if FSearchTimer = nil then
      begin
        FSearchTimer := TTimer.Create(nil);
        FSearchTimer.Enabled := False;
        FSearchTimer.OnTimer := @SearchTimerFired;
      end;
      FSearchTimer.Enabled := False;   // restart: the wait counts from the last keystroke
      FSearchTimer.Interval := FSearchDelay;
      FSearchTimer.Enabled := True;
    end;
  end;
end;

procedure TTyCustomSearchBox.SearchTimerFired(Sender: TObject);
begin
  if FSearchTimer <> nil then FSearchTimer.Enabled := False;
  if FSearchPending then InvokeSearch;
end;

procedure TTyCustomSearchBox.KeyDown(var Key: Word; Shift: TShiftState);
var
  enter: Boolean;
begin
  enter := (Key = VK_RETURN) and (Shift = []);
  inherited KeyDown(Key, Shift);
  if enter and (Key = VK_RETURN) and SearchesOnEnter then
  begin
    Key := 0;
    InvokeSearch;
  end;
end;

procedure TTyCustomSearchBox.InvokeSearch;
begin
  CancelPendingSearch;
  if ComponentState * [csLoading, csDestroying, csDesigning] <> [] then Exit;
  if Assigned(FOnInvokeSearch) then FOnInvokeSearch(Self);
end;

end.
