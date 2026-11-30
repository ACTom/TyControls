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
  for a 460 x 300 form: client 444 x 292, buffer 444 x 261). A CHILD window has no frame to take
  off, so a child reached the edge. Since #300 the form paints through a buffer of its real client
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
    { The form's background as last rendered, and what it was rendered from (see
      PaintFormBackground). }
    FBgCache: TTyPaintCache;
    FBgKey: string;
    FBgRenders: Integer;   // FOR THE TESTS: renders, not blits
    function GetPurpose: string;
  protected
    function GetStyleTypeKey: string; override;
    procedure Paint; override;
    { Paint's work, on any canvas: the owning form's background, from the cache when nothing
      it depends on has changed. AForm is the form Paint found (a TTyForm). }
    procedure PaintFormBackground(AForm: TCustomForm; ACanvas: TCanvas);
    property BgRenders: Integer read FBgRenders;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Drops the cached background, as a container's own Invalidate does (TTyPanel). }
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
  sentence for the user; '' when it can, and when the form has no Surface. It must fill the form
  (alClient at the client's origin, nothing of its own around or inside its edge), be shown and
  enabled, share the form's layout space with no other aligned control, carry nothing its
  controls inherit (font, hints, right-to-left, child sizing, popup menu, style class or
  override, cursor) and no event handler, and not come from an ancestor form. }
function TyFormSurfaceDissolveProblem(AForm: TCustomForm): string;

{ "Move controls out of the Surface": every control of AForm's Surface becomes the form's own
  child, in the Surface's z-order and at the Surface's place among the form's controls, keeping
  its bounds, Align, Anchors and BorderSpacing; an anchor to the Surface becomes an anchor to the
  form; the form's tab order runs through the moved controls where it ran through the Surface.
  Then the Surface is deleted: by ADelete, or freed when ADelete is nil. The form's TitleBar is
  untouched (it names the bar, wherever the bar sits).
  Returns False with AProblem set (TyFormSurfaceDissolveProblem) and changes nothing when the
  Surface cannot go; returns True and changes nothing when there is no Surface. Undo is the
  designer's business, not this routine's. }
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
  FBgCache.Free;
  inherited Destroy;
end;

procedure TTyCustomFormSurface.Invalidate;
begin
  if FBgCache <> nil then FBgCache.Drop;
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
  form background for every frame: 14 ms each, most of it laying the bitmap down with its
  transparency, which reads the canvas back to blend. This is TTyPanel's cache
  (TTyPaintCache) with one addition. A panel's look changes only through its own
  Invalidate; this surface paints the FORM's look, which also changes with what the form
  holds -- its StyleOverride, Color, PPI, the controller's theme -- and a change there need
  not reach the surface's Invalidate: one made on the controller's Model directly bumps the
  theme version and tells no control, and the direct path still showed it on the next
  paint. So the form's BackgroundCacheKey is compared on every paint, and a different key
  drops the cache.

  Only a background every pixel of which is opaque is kept: the cache is an opaque bitmap,
  and a translucent one (a glass theme letting the window behind show) is composited onto
  whatever the window holds, which a snapshot cannot reproduce -- that is rendered every
  time, as it always was. A kept background is the same bytes the direct path lays down: an
  opaque pixel drawn with transparency replaces the one under it. }
procedure TTyCustomFormSurface.PaintFormBackground(AForm: TCustomForm; ACanvas: TCanvas);
var
  frm: TTyForm;
  w, h: Integer;
  key: string;
  bmp: TBGRABitmap;
  themed: Boolean;
  sc: TTyCanvasScale;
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
  key := frm.BackgroundCacheKey;
  if FBgCache = nil then FBgCache := TTyPaintCache.Create;
  if key <> FBgKey then
  begin
    FBgCache.Drop;
    FBgKey := key;
  end;
  { At the device scale of the canvas it is blitted to the cache holds S times the pixels; a
    change of S is a change of size and renders again (TTyPaintCache.NeedsRender, #83). }
  sc := TyCanvasDeviceScale(ACanvas);
  if sc.Scale < 1 then sc.Scale := 1;
  if FBgCache.NeedsRender(w, h, sc) then
  begin
    Inc(FBgRenders);
    bmp := TBGRABitmap.Create(w * sc.Scale, h * sc.Scale, BGRAPixelTransparent);
    try
      themed := frm.PaintBackgroundInto(bmp, sc.Scale);
      if themed and TyBitmapIsOpaque(bmp) then
        bmp.Draw(FBgCache.Canvas, 0, 0, True)
      else
      begin
        FBgCache.Drop;   // nothing to keep: this frame is painted the way every frame was
        if themed then
          TyDrawRasterBitmap(ACanvas, Rect(0, 0, w, h), bmp, False)
        else
          frm.RenderBackgroundTo(ACanvas, ClientRect);
        Exit;
      end;
    finally
      bmp.Free;
    end;
  end;
  FBgCache.Blit(ACanvas);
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

function TyFormSurfaceDissolveProblem(AForm: TCustomForm): string;
var
  surf: TTyCustomFormSurface;
  c: TControl;
  i: Integer;
  what: string;
begin
  Result := '';
  surf := TyFindFormSurface(AForm);
  if surf = nil then Exit;
  if csAncestor in surf.ComponentState then
    Exit(rsTySurfaceMoveInherited);
  if (surf.Align <> alClient) or (surf.BorderWidth <> 0) or surf.AutoSize
     or (surf.BorderSpacing.Around <> 0) or (surf.BorderSpacing.Left <> 0)
     or (surf.BorderSpacing.Top <> 0) or (surf.BorderSpacing.Right <> 0)
     or (surf.BorderSpacing.Bottom <> 0) or (surf.BorderSpacing.InnerBorder <> 0)
     or (surf.Constraints.MinWidth <> 0) or (surf.Constraints.MinHeight <> 0)
     or (surf.Constraints.MaxWidth <> 0) or (surf.Constraints.MaxHeight <> 0) then
    Exit(rsTySurfaceMoveNotFilling);
  if not (surf.Visible and surf.Enabled) then
    Exit(rsTySurfaceMoveHidden);
  for i := 0 to AForm.ControlCount - 1 do
  begin
    c := AForm.Controls[i];
    if (c <> surf) and c.Visible and not (c.Align in [alNone, alCustom]) then
      Exit(Format(rsTySurfaceMoveAlignedSibling, [c.Name]));
  end;
  what := '';
  if not (ChildSizingIsDefault(surf.ChildSizing) and ChildSizingIsDefault(AForm.ChildSizing)) then
    what := 'ChildSizing'
  else if not surf.ParentFont and not surf.Font.IsEqual(AForm.Font) then
    what := 'Font'
  else if not surf.ParentShowHint and (surf.ShowHint <> AForm.ShowHint) then
    what := 'ShowHint'
  else if not surf.ParentBiDiMode and (surf.BiDiMode <> AForm.BiDiMode) then
    what := 'BiDiMode'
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
    Result := Format(rsTySurfaceMoveOwnSetting, [what]);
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
  formTabs, surfTabs: TTabEntries;
  order: array of TWinControl;
  zAt, i, j, n: Integer;
  side: TAnchorKind;
  c: TControl;
begin
  AProblem := '';
  surf := TyFindFormSurface(AForm);
  if surf = nil then Exit(True);
  AProblem := TyFormSurfaceDissolveProblem(AForm);
  if AProblem <> '' then Exit(False);

  { The form's tab order with the Surface's own sequence in the Surface's place. }
  formTabs := TabChildren(AForm);
  surfTabs := TabChildren(surf);
  order := nil;
  for i := 0 to High(formTabs) do
    if formTabs[i].Ctl = surf then
      for j := 0 to High(surfTabs) do
      begin
        SetLength(order, Length(order) + 1);
        order[High(order)] := surfTabs[j].Ctl;
      end
    else
    begin
      SetLength(order, Length(order) + 1);
      order[High(order)] := formTabs[i].Ctl;
    end;

  { The Surface's children in its z-order (Controls[] is back to front). }
  n := surf.ControlCount;
  SetLength(kids, n);
  for i := 0 to n - 1 do
    kids[i] := surf.Controls[i];
  zAt := AForm.GetControlIndex(surf);

  AForm.DisableAlign;
  try
    { The Surface fills the form's client from its origin (checked above), so a child's bounds
      mean the same place on the form as on the Surface. }
    for i := 0 to n - 1 do
    begin
      kids[i].Parent := AForm;
      AForm.SetControlIndex(kids[i], zAt + i);
    end;
    { The Surface now sits above them; an anchor to it becomes an anchor to the form, whose
      client edges are where the Surface's were. }
    for i := 0 to AForm.ControlCount - 1 do
    begin
      c := AForm.Controls[i];
      for side := Low(TAnchorKind) to High(TAnchorKind) do
        if c.AnchorSide[side].Control = surf then
          c.AnchorSide[side].Control := AForm;
    end;
    if Assigned(ADelete) then
      ADelete(surf)
    else
      surf.Free;
    for i := 0 to High(order) do
      order[i].TabOrder := i;
  finally
    AForm.EnableAlign;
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
