unit tyControls.FormSurface;

{$mode objfpc}{$H+}

{ TTyFormSurface — the content host forms written for TyControls 3.x keep their controls in.

  DEPRECATED: a TTyForm holds its title bar and controls directly, and new forms have no Surface.
  The class stays through 4.x so that a form file naming it still loads and works as before; it
  goes in 5.0. The final class is marked `deprecated`, so a unit that still declares one gets a
  compiler warning saying how to move off it: the "Move controls out of the Surface" command on
  the form's context menu at design time (TyDissolveFormSurface below does the work), or
  scripts/remove-form-surface.py for form files in bulk. The library itself refers to
  TTyCustomFormSurface, and names the final class only where it registers it, with the warning
  switched off there.

  Why it was needed: on Win32 a double-buffered resizable form left its right and bottom rows
  unpainted. The cause was the LCL's double buffer, not the window manager: PrepareDoubleBuffer
  sizes its bitmap with GetWindowSize, which takes a frame worked out from the window STYLE off the
  window rectangle, while TTyForm's own WM_NCCALCSIZE gives the window a larger client (measured
  for a 460 x 300 form before #313: client 444 x 292, buffer 444 x 261; since #313 the LCL reads a
  TTyForm's visible window instead). A CHILD window has no frame to take off, so a child reached
  the edge. Since #300 the form paints through a buffer of its real client
  size (tyControls.Win32ClientBuffer) and needs no child for that; a form may hold its controls
  directly. This class stays so that forms written with it keep loading and looking the same.

  What it does while it exists: an alClient container that fills the form client, renders the
  themed `form` background (delegated back to the form so the theme/controller/backdrop logic stays
  in one place) and hosts the controls. Being a child window it paints to the window's right and
  bottom edge, which on Windows a form could not do itself before 4.0. Because the controls are
  ITS children, graphic (windowless) controls such as TTyLabel paint onto the surface's own canvas
  and stay visible — beside it, on the form, they would be hidden behind it. It is streamed from
  the .lfm as `object Surface: TTyFormSurface` with the controls nested under it. }

interface

uses
  Classes, Controls, Graphics, Forms, tyControls.Base, tyControls.StrConsts;

type
  TTyCustomFormSurface = class(TTyCustomControl)
  private
    FBgRenders: Integer;   // FOR THE TESTS: renders (not copies) of the form's background for this surface
    function GetPurpose: string;
  protected
    function GetStyleTypeKey: string; override;
    procedure Paint; override;
    { Paint's work, on any canvas: the owning form's background, from the form's cache when
      nothing it depends on has changed (TTyForm.PaintBackgroundCached). AForm is the form Paint
      found (a TTyForm). }
    procedure PaintFormBackground(AForm: TCustomForm; ACanvas: TCanvas);
    property BgRenders: Integer read FBgRenders;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Drops the form's cached background, as a container's own Invalidate does (TTyPanel). }
    procedure Invalidate; override;
    { The Surface is no longer needed and will be removed in TyControls 5.0. Move its controls
      onto the form: "Move controls out of the Surface" on the form's context menu, or
      scripts/remove-form-surface.py for form files in bulk.

      (This comment is what the Object Inspector shows in its description pane, so it is written for
      the user -- it sits on both declarations, TTyCustomFormSurface's and TTyFormSurface's -- and
      says what rsTySurfacePurpose and the '...' dialog text in tyControls.Design.PropEditors /
      rsDtSurfacePurposeText say.) }
    property Purpose: string read GetPurpose;
  end;

  { TTyFormSurface publishes TTyCustomFormSurface's properties; everything lives in TTyCustomFormSurface.
    Deprecated: the message below is what the compiler prints for every unit that names the class.
    tyControls.Form re-exports it under the same name with the same message. }
  TTyFormSurface = class(TTyCustomFormSurface)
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
    property ChildSizing;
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
    { The Surface is no longer needed and will be removed in TyControls 5.0. Move its controls
      onto the form: "Move controls out of the Surface" on the form's context menu, or
      scripts/remove-form-surface.py for form files in bulk.

      (This comment is what the Object Inspector shows in its description pane, so it is written for
      the user -- it sits on both declarations, TTyCustomFormSurface's and TTyFormSurface's -- and
      says what rsTySurfacePurpose and the '...' dialog text in tyControls.Design.PropEditors /
      rsDtSurfacePurposeText say.) }
    property Purpose;
    { A "custom" base (TTyCustomControl) does not publish these; the container needs them published so
      a streamed `object Surface` can carry `Align = alClient`. All three are HIDDEN in the Object
      Inspector by the design-time package (see tyControls.Design) — published for streaming only. }
    property Align;
    property Anchors;
  { One literal: FPC takes nothing else after `deprecated` (no concatenation, no constant). }
  end deprecated 'TTyFormSurface is no longer needed and will be removed in TyControls 5.0. Move its controls onto the form: "Move controls out of the Surface" on the form''s context menu at design time, or scripts/remove-form-surface.py.';

  { Deletes the Surface once its controls are out (TyDissolveFormSurface). The design-time command
    deletes it through the designer, so that the IDE drops the form's published field. }
  TTySurfaceDeleteEvent = procedure(ASurface: TTyCustomFormSurface) of object;

{ The Surface AForm holds: a direct child of the form that the form owns; nil when there is none. }
function TyFindFormSurface(AForm: TCustomForm): TTyCustomFormSurface;

{ Why AForm's Surface cannot be taken away without changing how the form looks or behaves, as a
  sentence for the user; '' when it can, and when the form has no Surface. The list, the same
  one scripts/remove-form-surface.py applies to form files (each with a test on both sides):
    1. the Surface comes from an ancestor form;
    2. the form holds more than one Surface;
    3. it does not fill the form exactly: Align is not alClient, its rectangle is not the form's
       client rectangle, or its BorderSpacing, BorderWidth, Constraints or AutoSize, or the
       form's ChildSizing or scroll range, is set;
    4. it is hidden or disabled;
    5. another control, visible or not, sits on the form beside it;
    6. it has a setting its controls inherit or that shows: Color / ParentColor, ParentFont,
       ParentShowHint, ParentBiDiMode, ChildSizing, Hint, PopupMenu, StyleClass, StyleOverride,
       Cursor, TabStop;
    7. it has an event handler;
    8. a property of the form or of a component on it names the Surface (ActiveControl, an
       AnchorSide, ...). }
function TyFormSurfaceDissolveProblem(AForm: TCustomForm): string;

{ "Move controls out of the Surface": every control of AForm's Surface becomes the form's own
  child, in the Surface's z-order, keeping its bounds, Align, Anchors, BorderSpacing and its
  place in the tab order. Then the Surface is deleted: by ADelete, or freed when ADelete is nil.
  The form's TitleBar is untouched (it names the bar, wherever the bar sits).
  Returns False with AProblem set (TyFormSurfaceDissolveProblem) and changes nothing when the
  Surface cannot go; returns True and changes nothing when there is no Surface. Everything is
  checked before anything moves; if moving a control raises, the controls already moved are put
  back (parent, bounds, z-order, tab order) and the exception goes on. Undo is the designer's
  business, not this routine's. }
function TyDissolveFormSurface(AForm: TCustomForm; ADelete: TTySurfaceDeleteEvent;
  out AProblem: string): Boolean;

implementation

uses
  SysUtils, TypInfo,
  BGRABitmap, BGRABitmapTypes, tyControls.Painter,
  tyControls.Form;   // TTyForm (implementation-section cycle with Form.pas, legal)

constructor TTyCustomFormSurface.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls];   // it hosts the form's controls (drop target)
end;

destructor TTyCustomFormSurface.Destroy;
begin
  inherited Destroy;
end;

procedure TTyCustomFormSurface.Invalidate;
var
  frm: TCustomForm;
begin
  frm := GetParentForm(Self);
  if frm is TTyForm then TTyForm(frm).DropBackgroundCache;
  inherited Invalidate;
end;

function TTyCustomFormSurface.GetPurpose: string;
begin
  Result := rsTySurfacePurpose;   // one-liner in the OI; the '...' editor explains the full why
end;

function TTyCustomFormSurface.GetStyleTypeKey: string;
begin
  // The surface has NO CSS of its own — it renders the owner form's `form` background (see Paint),
  // and hosts controls that resolve their own styles. A neutral key means no accidental TyForm
  // padding/border is applied to the surface's own layout.
  Result := 'TyFormSurface';
end;

procedure TTyCustomFormSurface.Paint;
var
  frm: TCustomForm;
begin
  // Delegate the themed `form` background to the owning form (keeps controller + backdrop/glass in
  // one place); we paint it onto OUR canvas, which — being a child window — reaches the true edge
  // and thus covers the form's dead band.
  frm := GetParentForm(Self);
  if frm is TTyForm then
  begin
    TTyForm(frm).EnsureBackdrop;                         // keep the glass backdrop snapshot current
    PaintFormBackground(frm, Canvas);                    // themed `form` bg -> covers the dead band
  end
  else
    inherited Paint;
end;

{ THE FORM'S BACKGROUND IS RENDERED ONCE PER LOOK.
  A windowless control's repaint damages its parent, and for every control placed on a form
  the parent is this surface: a spinner turning on a 1200 x 800 form re-rendered the whole
  form background for every frame. The rendered background is kept by the FORM since #301
  (TTyForm.PaintBackgroundCached: one cache, keyed on BackgroundCacheKey, opaque backgrounds
  only), so that a form without a Surface keeps it too; the surface paints through it at its
  own size. }
procedure TTyCustomFormSurface.PaintFormBackground(AForm: TCustomForm; ACanvas: TCanvas);
var
  frm: TTyForm;
  w, h, before: Integer;
begin
  frm := AForm as TTyForm;
  w := ClientWidth;
  h := ClientHeight;
  { The designer repaints rarely and streams while it does, so cache only at run time. }
  if (csDesigning in ComponentState) or (w <= 0) or (h <= 0) then
  begin
    frm.RenderBackgroundTo(ACanvas, ClientRect);
    Exit;
  end;
  before := frm.BackgroundRenders;
  frm.PaintBackgroundCached(ACanvas, w, h);
  Inc(FBgRenders, frm.BackgroundRenders - before);
end;

{ ---- Moving the controls out of the Surface (#302) ---- }

function TyFindFormSurface(AForm: TCustomForm): TTyCustomFormSurface;
var
  i: Integer;
begin
  Result := nil;
  if AForm = nil then Exit;
  for i := 0 to AForm.ControlCount - 1 do
    if (AForm.Controls[i] is TTyCustomFormSurface) and (AForm.Controls[i].Owner = AForm) then
      Exit(TTyCustomFormSurface(AForm.Controls[i]));
end;

{ A child sizing nobody touched: what a fresh container has. }
function ChildSizingIsDefault(ASizing: TControlChildSizing): Boolean;
var
  fresh: TControlChildSizing;
begin
  fresh := TControlChildSizing.Create(nil);
  try
    Result := ASizing.IsEqual(fresh);
  finally
    fresh.Free;
  end;
end;

{ The first event of ASurface that has a handler, '' when none has. }
function AssignedEvent(ASurface: TControl): string;
var
  props: PPropList;
  n, i: Integer;
  m: TMethod;
begin
  Result := '';
  n := GetPropList(ASurface, props);
  try
    for i := 0 to n - 1 do
      if props^[i]^.PropType^.Kind = tkMethod then
      begin
        m := GetMethodProp(ASurface, props^[i]);
        if (m.Code <> nil) or (m.Data <> nil) then
          Exit(props^[i]^.Name);
      end;
  finally
    if n > 0 then FreeMem(props);
  end;
end;

{ 'Owner.Property' for the first published object property, of AForm or of a component it owns
  (and of the plain persistents they hold, such as an AnchorSide), whose value is ATarget; ''
  when none is. ATarget's own properties do not count. }
function ReferenceTo(AForm: TCustomForm; ATarget: TComponent): string;

  function Scan(AObj: TObject; const APath: string; ADepth: Integer): string;
  var
    props: PPropList;
    n, i: Integer;
    v: TObject;
  begin
    Result := '';
    if (AObj = nil) or (ADepth > 3) then Exit;
    n := GetPropList(AObj, props);
    try
      for i := 0 to n - 1 do
      begin
        if props^[i]^.PropType^.Kind <> tkClass then Continue;
        try
          v := GetObjectProp(AObj, props^[i]);
        except
          v := nil;   // a getter that cannot answer now names nothing
        end;
        if v = ATarget then
          Exit(APath + '.' + props^[i]^.Name);
        { a component is scanned as itself, below; a plain persistent (AnchorSide, Font,
          BorderSpacing ...) belongs to its holder }
        if (v is TPersistent) and not (v is TComponent) then
        begin
          Result := Scan(v, APath + '.' + props^[i]^.Name, ADepth + 1);
          if Result <> '' then Exit;
        end;
      end;
    finally
      if n > 0 then FreeMem(props);
    end;
  end;

var
  i: Integer;
  side: TAnchorKind;
  c: TComponent;
begin
  Result := Scan(AForm, AForm.Name, 0);
  if Result <> '' then Exit;
  for i := 0 to AForm.ComponentCount - 1 do
  begin
    c := AForm.Components[i];
    if c = ATarget then Continue;
    { the anchors, whether or not a control publishes them }
    if c is TControl then
      for side := Low(TAnchorKind) to High(TAnchorKind) do
        if TControl(c).AnchorSide[side].Control = ATarget then
          Exit(c.Name + '.AnchorSide' + Copy(GetEnumName(TypeInfo(TAnchorKind), Ord(side)), 3, 10));
    Result := Scan(c, c.Name, 0);
    if Result <> '' then Exit;
  end;
end;

function TyFormSurfaceDissolveProblem(AForm: TCustomForm): string;
var
  surf: TTyCustomFormSurface;
  c: TControl;
  i, n: Integer;
  what: string;
begin
  Result := '';
  surf := TyFindFormSurface(AForm);
  if surf = nil then Exit;
  // 1. inherited
  if (csAncestor in surf.ComponentState) or (csInline in surf.ComponentState) then
    Exit(rsTySurfaceMoveInherited);
  // 2. more than one Surface
  n := 0;
  for i := 0 to AForm.ControlCount - 1 do
    if AForm.Controls[i] is TTyCustomFormSurface then Inc(n);
  if n > 1 then
    Exit(rsTySurfaceMoveSeveral);
  // 3. not filling the form exactly
  if (surf.Align <> alClient) or (surf.BorderWidth <> 0) or surf.AutoSize
     or (surf.BorderSpacing.Around <> 0) or (surf.BorderSpacing.Left <> 0)
     or (surf.BorderSpacing.Top <> 0) or (surf.BorderSpacing.Right <> 0)
     or (surf.BorderSpacing.Bottom <> 0) or (surf.BorderSpacing.InnerBorder <> 0)
     or (surf.Constraints.MinWidth <> 0) or (surf.Constraints.MinHeight <> 0)
     or (surf.Constraints.MaxWidth <> 0) or (surf.Constraints.MaxHeight <> 0)
     or not ChildSizingIsDefault(AForm.ChildSizing)
     or (AForm.HorzScrollBar.Range <> 0) or (AForm.VertScrollBar.Range <> 0) then
    Exit(rsTySurfaceMoveNotFilling);
  { The move keeps every control's Left / Top, which mean the same place on the form only when
    the Surface's top-left IS the form's client origin and it is the client's size -- checked on
    the rectangles as they are now, not on the properties that usually make them so (a form's
    BorderWidth puts an alClient Surface at (BorderWidth, BorderWidth)). At run time on GTK3 the
    form insets its alignment rectangle by a resize gutter, so the Surface does not sit at the
    origin there and the move is refused. In the designer no form has the gutter (#304), on GTK2
    the resize ring is outside the client and on Qt the resize zone lies over it, so none of them
    moves the Surface off it. }
  if (surf.Left <> 0) or (surf.Top <> 0) or (surf.Width <> AForm.ClientWidth)
     or (surf.Height <> AForm.ClientHeight) then
    Exit(rsTySurfaceMoveNotFilling);
  // 4. hidden or disabled
  if not (surf.Visible and surf.Enabled) then
    Exit(rsTySurfaceMoveHidden);
  // 5. another control beside it: an aligned one, even hidden, would share the layout (shown
  // later, it shrinks what the Surface filled); any other one would have to be merged into the
  // moved controls' z-order and tab order
  for i := 0 to AForm.ControlCount - 1 do
  begin
    c := AForm.Controls[i];
    if c <> surf then
      Exit(Format(rsTySurfaceMoveSibling, [c.Name]));
  end;
  // 6. a setting its controls inherit, or one that shows on it; 7. an event handler
  what := '';
  if not ChildSizingIsDefault(surf.ChildSizing) then
    what := 'ChildSizing'
  { a Color of its own: what the form file would store. The colour TTyCustomControl gives a
    container from the theme at run time (KeepColorThemed) is derived and not counted. }
  else if surf.ColorIsStored then
    what := 'Color'
  else if not surf.ParentFont then
    what := 'Font'
  else if not surf.ParentShowHint then
    what := 'ShowHint'
  else if not surf.ParentBiDiMode then
    what := 'BiDiMode'
  else if surf.Hint <> '' then
    what := 'Hint'
  else if surf.TabStop then
    what := 'TabStop'
  else if surf.PopupMenu <> nil then
    what := 'PopupMenu'
  else if surf.StyleClass <> '' then
    what := 'StyleClass'
  else if surf.StyleOverride <> '' then
    what := 'StyleOverride'
  else if surf.Cursor <> crDefault then
    what := 'Cursor'
  else
    what := AssignedEvent(surf);
  if what <> '' then
    Exit(Format(rsTySurfaceMoveOwnSetting, [what]));
  // 8. named by a property of the form or of a component on it
  what := ReferenceTo(AForm, surf);
  if what <> '' then
    Result := Format(rsTySurfaceMoveReferenced, [what]);
end;

type
  { Remembers a control's tab position while the order is rebuilt. }
  TTabEntry = record
    Ctl: TWinControl;
    Order: Integer;
  end;
  TTabEntries = array of TTabEntry;

{ AParent's windowed children in tab order. }
function TabChildren(AParent: TWinControl): TTabEntries;
var
  i, j: Integer;
  e: TTabEntry;
begin
  Result := nil;
  for i := 0 to AParent.ControlCount - 1 do
    if AParent.Controls[i] is TWinControl then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)].Ctl := TWinControl(AParent.Controls[i]);
      Result[High(Result)].Order := TWinControl(AParent.Controls[i]).TabOrder;
    end;
  { insertion sort by TabOrder; ties keep the list order }
  for i := 1 to High(Result) do
  begin
    e := Result[i];
    j := i - 1;
    while (j >= 0) and (Result[j].Order > e.Order) do
    begin
      Result[j + 1] := Result[j];
      Dec(j);
    end;
    Result[j + 1] := e;
  end;
end;

function TyDissolveFormSurface(AForm: TCustomForm; ADelete: TTySurfaceDeleteEvent;
  out AProblem: string): Boolean;
var
  surf: TTyCustomFormSurface;
  kids: array of TControl;
  bounds: array of TRect;
  tabs: TTabEntries;
  i, j, n, moved: Integer;
begin
  AProblem := '';
  surf := TyFindFormSurface(AForm);
  if surf = nil then Exit(True);
  AProblem := TyFormSurfaceDissolveProblem(AForm);
  if AProblem <> '' then Exit(False);

  { Everything the move changes, kept to put back: the Surface's children in its z-order
    (Controls[] is back to front), their bounds, and its tab sequence. The Surface is the only
    control on the form (checked), so these become the form's z-order and tab sequence. }
  n := surf.ControlCount;
  SetLength(kids, n);
  SetLength(bounds, n);
  for i := 0 to n - 1 do
  begin
    kids[i] := surf.Controls[i];
    bounds[i] := kids[i].BoundsRect;
  end;
  tabs := TabChildren(surf);

  { The form's design-time warnings (a windowless control put beside the Surface, the Surface
    deleted with its controls) describe a user's mistake, not this move: keep them quiet. }
  if AForm is TTyForm then TTyForm(AForm).MovingSurfaceControls := True;
  AForm.DisableAlign;
  try
    { The Surface fills the form's client from its origin (checked), so a child's bounds mean
      the same place on the form as on the Surface. }
    moved := 0;
    try
      for i := 0 to n - 1 do
      begin
        kids[i].Parent := AForm;
        AForm.SetControlIndex(kids[i], i);
        moved := i + 1;
      end;
    except
      { put back what moved, as it was, and let the error go on }
      for i := moved - 1 downto 0 do
        kids[i].Parent := surf;
      for i := 0 to n - 1 do
      begin
        surf.SetControlIndex(kids[i], i);
        kids[i].BoundsRect := bounds[i];
      end;
      for j := 0 to High(tabs) do
        tabs[j].Ctl.TabOrder := tabs[j].Order;
      raise;
    end;
    if Assigned(ADelete) then
      ADelete(surf)
    else
      surf.Free;
    { joining the form appended each windowed control to its tab list: give the sequence back }
    for j := 0 to High(tabs) do
      tabs[j].Ctl.TabOrder := j;
  finally
    AForm.EnableAlign;
    if AForm is TTyForm then TTyForm(AForm).MovingSurfaceControls := False;
  end;
  Result := True;
end;

initialization
  // Register for streaming so a .lfm `object Surface: TTyFormSurface` written for 3.x resolves. Not
  // on the component palette (no RegisterComponents). Registering names the deprecated final class:
  // the one place in this unit where that warning is ours to switch off.
  {$PUSH}{$WARN SYMBOL_DEPRECATED OFF}
  RegisterClass(TTyFormSurface);
  {$POP}

end.
