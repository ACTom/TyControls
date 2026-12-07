unit test.adoptwatch;
{$mode objfpc}{$H+}

{ #380's instruments, shared by the two things that borrow a control and hand it back: the
  popover (test.popover) and the popup surface the ribbon flies its page out in
  (test.popupsurface). One watches the borrowed control, the other counts its form's layout
  passes; both work with nothing on screen. A helper: it registers no tests of its own. }

interface

uses
  Classes, Types, Controls, Forms;

type
  { A content control that watches itself being handed back. Each change to its parent, its
    visibility or its bounds is checked as it lands: is it now SHOWING on its own form (Home),
    and if so, is it where it belongs there (HomeBounds)? }
  TWatchedContent = class(TWinControl)
  protected
    procedure SetParent(NewParent: TWinControl); override;
    procedure SetVisible(Value: Boolean); override;
    procedure ChangeBounds(ALeft, ATop, AWidth, AHeight: Integer;
      KeepBase: Boolean); override;
  public
    Home: TWinControl;
    HomeBounds: TRect;
    Watching: Boolean;
    ShownOnHome: Integer;      // changes after which it was showing on Home
    ShownMisplaced: Integer;   // the ones of those where it was not at HomeBounds
    procedure Look;
  end;

  { A form that counts its layout passes. A form on screen lays itself out again after every
    change to a control on it, unless the changes are made under one hold on its layout
    (DisableAlign), and then once, when the hold comes off (DoAllAutoSize). This form is not on
    screen, so LCL only notes the first kind; it is counted as the pass it would be. }
  TLayoutCountForm = class(TForm)
  protected
    procedure DoAllAutoSize; override;
  public
    Passes: Integer;
    procedure AdjustSize; override;
  end;

{ The check TWatchedContent makes, for a watched control of another class (#382: a ribbon
  group): is AControl now showing on AHome, and if so, anywhere but AHomeBounds? }
procedure LookAt(AControl: TControl; AHome: TWinControl; const AHomeBounds: TRect;
  var AShownOnHome, AShownMisplaced: Integer);

{ A form that counts its layout passes, with the watched content on it at ABounds, shown or
  hidden and aligned as the test says. The form owns the content. }
function NewWatchedHome(out AContent: TWatchedContent; const ABounds: TRect;
  AVisible: Boolean; AAlign: TAlign): TLayoutCountForm;

implementation

procedure LookAt(AControl: TControl; AHome: TWinControl; const AHomeBounds: TRect;
  var AShownOnHome, AShownMisplaced: Integer);
begin
  if (AHome = nil) or (AControl.Parent <> AHome) or not AControl.Visible then Exit;
  Inc(AShownOnHome);
  if not EqualRect(AControl.BoundsRect, AHomeBounds) then Inc(AShownMisplaced);
end;

procedure TWatchedContent.Look;
begin
  if Watching then LookAt(Self, Home, HomeBounds, ShownOnHome, ShownMisplaced);
end;

procedure TWatchedContent.SetParent(NewParent: TWinControl);
begin
  inherited SetParent(NewParent);
  Look;
end;

procedure TWatchedContent.SetVisible(Value: Boolean);
begin
  inherited SetVisible(Value);
  Look;
end;

procedure TWatchedContent.ChangeBounds(ALeft, ATop, AWidth, AHeight: Integer;
  KeepBase: Boolean);
begin
  inherited ChangeBounds(ALeft, ATop, AWidth, AHeight, KeepBase);
  Look;
end;

procedure TLayoutCountForm.DoAllAutoSize;
begin
  Inc(Passes);
  inherited DoAllAutoSize;
end;

procedure TLayoutCountForm.AdjustSize;
begin
  // Nothing holds the layout: a form on screen would run its pass right here.
  if AutoSizingLockCount = 0 then Inc(Passes);
  inherited AdjustSize;
end;

function NewWatchedHome(out AContent: TWatchedContent; const ABounds: TRect;
  AVisible: Boolean; AAlign: TAlign): TLayoutCountForm;
begin
  Result := TLayoutCountForm.CreateNew(nil);
  Result.SetBounds(0, 0, 400, 300);
  AContent := TWatchedContent.Create(Result);
  AContent.Parent := Result;
  AContent.BoundsRect := ABounds;
  AContent.Align := AAlign;
  AContent.Visible := AVisible;
  AContent.Home := Result;
  AContent.HomeBounds := AContent.BoundsRect;
end;

end.
