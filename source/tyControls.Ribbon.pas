unit tyControls.Ribbon;
{$mode objfpc}{$H+}

{ Phase-3 R1 — the Ribbon skeleton: three tightly-coupled controls in one unit.

  TTyRibbon      — a top-docked command surface. Extends TTyCustomTabStrip (reusing
                   its whole tab-header engine: layout/render/click/hover/keyboard),
                   so the ribbon's tab strip is a tab strip. Below the strip it hosts
                   the ACTIVE page's group band. Pages are TTyRibbonPage children,
                   owned by the form and streamed via the default GetChildren (exactly
                   the TTyPageControl pattern). Ribbon tabs reuse the 'TyTab' token for
                   now; the surface below is 'TyRibbon'.
  TTyRibbonPage  — one tab: a themed band that hosts TTyRibbonGroups (which flow
                   left->right via Align=alLeft). Caption is the TAB label. Mirrors
                   TTyTabSheet's design-time flags + self-registration.
  TTyRibbonGroup — a labelled group box: a bottom caption band + a right separator,
                   hosting command controls (the Batch-C buttons) in the area above
                   the caption. Optional dialog-launcher arrow (bottom-right).

  Runtime tab-click switches the active page (the base's SetTabIndex -> DoSelectTab).
  Pure geometry (TyRibbonGroupContentRect) is unit-tested headlessly; rendering, the
  IDE designer, and interaction need a real machine. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, Forms, LCLType, ExtCtrls,
  ComCtrls,                          // TTabPosition, for the HeaderTabPosition decline
  tyControls.Types, tyControls.Controller, tyControls.Painter, tyControls.Base,
  tyControls.TabStrip, tyControls.RibbonBackstage, tyControls.PopupSurface,
  tyControls.Button, tyControls.KeyTips;

type
  TTyCustomRibbonPage = class;
  TTyRibbonPage = class;
  TTyCustomRibbonGroup = class;
  TTyRibbonGroup = class;

  { The ribbon host. Extends the tab-header engine; adds page management (identical
    in shape to TTyPageControl). }
  TTyCustomRibbon = class(TTyCustomTabStrip)
  private
    FPages: array of TTyCustomRibbonPage;         // ALL pages, in child order
    FVisible: array of Integer;             // visible tab index -> FPages index
    FActiveContexts: TStringList;           // active context names (case-insensitive)
    FDestroying: Boolean;
    FMinimized: Boolean;
    FExpandedHeight: Integer;               // Height to restore when un-minimized
    FShowFileTab: Boolean;
    FFileTabCaption: TCaption;
    FFileTabWidth: Integer;                 // logical px
    FFileTabWidthExplicit: Boolean;         // True once a host/.lfm pins FileTabWidth; else follow --ribbon-file-tab-width
    FBackstage: TTyCustomRibbonBackstage;
    FShowCollapseBtn: Boolean;
    FFlyout: TTyPopupSurface;        // transient page band shown while Minimized
    FKeyTips: Boolean;
    FKeyTipsActive: Boolean;
    FKeyTipKeys: TKeyTipArray;       // one access key per tab
    FFileKeyTip: string;             // #177: the File tab's, '' without a File tab
    { #177: Alt is held since a key-down of its own; FAltChord = another key came while it was
      (Alt+Tab, a mnemonic) -- then its release is not a tap and shows nothing. }
    FAltHeld, FAltChord: Boolean;
    FAltTimer: TTimer;               // watches for Alt's release while it is held
    FOnFileTab: TNotifyEvent;
    procedure ShowFlyout;
    procedure FlyoutClosed(Sender: TObject);
    procedure SetKeyTips(AValue: Boolean);
    procedure AppKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure AppDeactivate(Sender: TObject);
    procedure AltWatchTick(Sender: TObject);
    procedure OpenFileTab;
    procedure RebuildKeyTipKeys;
    procedure DrawKeyTips;
    procedure SetMinimized(AValue: Boolean);
    procedure SetShowFileTab(AValue: Boolean);
    procedure SetFileTabCaption(const AValue: TCaption);
    procedure SetFileTabWidth(AValue: Integer);
    function  GetFileTabWidth: Integer;
    procedure SetBackstage(AValue: TTyCustomRibbonBackstage);
    procedure SetShowCollapseButton(AValue: Boolean);
    function FileTabWidthPx: Integer;
    function CollapseRectPx: TRect;
    procedure DrawFileTab;
    procedure DrawCollapseButton;
    function GetPage(AIndex: Integer): TTyCustomRibbonPage;
    function GetActivePage: TTyCustomRibbonPage;
    procedure SetActivePage(AValue: TTyCustomRibbonPage);
    procedure ShowOnlyVisible(AVisIdx: Integer);
    procedure RebuildVisible;
    function  PageVisible(APageIdx: Integer): Boolean;
    { Re-derive the visible tab list + re-anchor the active tab on the SAME page object
      (AOldActive) it had before the change, clamping to the first visible tab when that
      page became hidden/removed. Callers capture AOldActive BEFORE mutating FPages. }
    procedure ReconcileVisibleFrom(AOldActive: TTyCustomRibbonPage; AFireChange: Boolean);
  protected
    function  GetTabCount: Integer; override;
    function  GetTabCaption(AIndex: Integer): string; override;
    function  GetStyleTypeKey: string; override;
    procedure DoSelectTab(AIndex: Integer); override;
    procedure DoReorderTabs(AFromIndex, AToIndex: Integer); override;
    procedure RemoveTabData(AIndex: Integer); override;
    { Designer tab clicks flip pages here too. Safe by geometry: the base answers the
      designer hit-test only for points inside its TAB rects, and every piece of ribbon
      chrome -- the File pseudo-tab (x < HeaderLeftInset), the collapse chevron
      (CollapseRectPx), the KeyTip chips -- lives outside them, so those keep answering 0
      and a designer click there still just selects the ribbon. The double-click-minimize
      gesture is additionally gated off at design time in MouseDown. }
    function  DesignTabClicksEnabled: Boolean; override;
    function  HeaderLeftInset: Integer; override;
    { The ribbon does NOT mirror, and declines here rather than half-mirroring. The base's
      header band is ready to (see TTyCustomTabStrip.HeaderRightToLeft), but the ribbon's own
      chrome is not: the File tab is painted and hit-tested at x in [0, FileTabWidthPx), the
      collapse chevron sits at CollapseRectPx, the Alt KeyTip chips are centred on the tab
      rects, and MouseDown gates two gestures on `X >= HeaderLeftInset`. Mirroring the strip
      underneath all of that is exactly the "drawn on one side, answers on the other" defect
      the mirroring programme exists to avoid, so whoever wants a right-to-left ribbon has to
      move that chrome and those hit tests in the same commit as deleting this override.
      tests/test.rtl.pas TRtlExclusionTest pins it. }
    function  HeaderRightToLeft: Boolean; override;
    { And the ribbon does NOT move its tab band off the top edge, for the same reason and
      with the same evidence: the File tab is painted and hit-tested at x in
      [0, FileTabWidthPx), the collapse chevron sits at CollapseRectPx, and MouseDown gates
      two gestures on `X >= HeaderLeftInset` -- all of which assume a horizontal band along
      the top. TabPosition is deliberately NOT published on this class (it is published on
      TTyPageControl and TTyTabSet only), but it IS public on the base, so hand-written code
      could still set it; refusing here is what makes that harmless rather than a strip
      drawn down the left with the ribbon's own chrome left behind at the top. }
    function  HeaderTabPosition: TTabPosition; override;
    { And it does not fold its tabs onto a second row, for the third time and the same
      evidence: the File tab is sized `MulDiv(TabHeight, ppi, 96)` tall, the collapse
      chevron is placed against that same one-row height, the minimised fly-out hangs off
      it, and both MouseDown gates test `Y < h` for a single row. A folded band would be
      RowCount rows deep with all of that still measuring one. }
    function  HeaderMultiLine: Boolean; override;
    procedure AdjustClientRect(var ARect: TRect); override;
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure SetController(AValue: TTyCustomStyleController); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    procedure CreateWnd; override;
    procedure UnregisterPage(APage: TTyCustomRibbonPage; AFree: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Public so TTyRibbonPage.SetParent (same unit) can self-register. Idempotent. }
    { KeyTips: show/hide the Alt access-key badges over the tab strip. Pressing a tab's key
      switches to it. Also toggled by pressing Alt on the parent form. }
    procedure ShowKeyTips;
    procedure HideKeyTips;
    procedure ToggleKeyTips;
    { #177: the KeyTip keys, as the application's key-down-before handler hands them on for the
      ribbon's form, and Alt's release. Public as the ribbon's own seam: no form's OnKeyDown or
      KeyPreview is taken over for them any more. }
    procedure KeyTipKeyDown(var Key: Word; Shift: TShiftState);
    procedure AltReleased;
    property KeyTipsShowing: Boolean read FKeyTipsActive;
    procedure RegisterPage(APage: TTyCustomRibbonPage);
    function AddPage(const ACaption: string): TTyRibbonPage;
    procedure RemovePage(AIndex: Integer);
    function PageCount: Integer;
    { Contextual tabs: a page whose Context is non-empty is only shown as a tab while
      that context is active. Activating/deactivating a context re-lays the strip and
      re-anchors the selection. Context names are case-insensitive. }
    procedure ShowContext(const AName: string);
    procedure HideContext(const AName: string);
    function  IsContextActive(const AName: string): Boolean;
    { Called by a page whose Context changed (same unit). }
    procedure PageContextChanged;
    property Pages[AIndex: Integer]: TTyCustomRibbonPage read GetPage;
    property ActivePage: TTyCustomRibbonPage read GetActivePage write SetActivePage;
    property Align default alTop;
    property ActivePageIndex: Integer read FTabIndex write SetTabIndex default -1;
    { When True the group band collapses so only the tab strip shows (the ribbon's
      Height shrinks to the tab-header height); setting it back restores the previous
      Height. The transient show-page-on-tab-click overlay is a GUI follow-up. }
    property Minimized: Boolean read FMinimized write SetMinimized default False;
    { A modern-Office "File" tab at the LEFT of the tab strip (accent-styled). Clicking
      it opens Backstage (if assigned) and/or fires OnFileTab — it does NOT switch pages. }
    property FileTab: Boolean read FShowFileTab write SetShowFileTab default False;
    { Typed TCaption, not string, and that is load-bearing rather than cosmetic: LCL's
      form translator only walks a property whose type is exactly TTranslateString (which
      TCaption is) -- lcltranslator.pas GetIdentifierPath bails on anything else. Declared
      as a plain string, a caption set in the designer was UNREACHABLE by the translator,
      which is why the File tab was the one part of examples/classic/ribbon that stayed English
      under every locale.

      The default is the English literal 'File' and NOT a resourcestring, for the same
      reason TTyDateTimePicker.TextForNullDate is a literal: a property default that
      changes with the locale makes the .lfm a form writes depend on the language it was
      saved under. A localised File tab comes from the designer (where the translator now
      picks it up automatically) or from assigning a resourcestring in code. }
    property FileTabCaption: TCaption read FFileTabCaption write SetFileTabCaption;
    { Left File-tab width in logical px. Left unset it follows the theme's
      --ribbon-file-tab-width token (density-aware); set it explicitly and that value wins
      and is streamed. Streamed only when explicitly set (stored FFileTabWidthExplicit). }
    property FileTabWidth: Integer read GetFileTabWidth write SetFileTabWidth stored FFileTabWidthExplicit;
    property Backstage: TTyCustomRibbonBackstage read FBackstage write SetBackstage;
    { A collapse/expand chevron at the RIGHT end of the tab strip that toggles Minimized
      (like Office). Double-clicking any tab also toggles Minimized. }
    property ShowCollapseButton: Boolean read FShowCollapseBtn write SetShowCollapseButton default True;
    { When True (default), pressing Alt on the parent form shows access-key badges over the
      tabs (Office KeyTips); typing a badge's letter switches to that tab, Escape hides them. }
    property KeyTips: Boolean read FKeyTips write SetKeyTips default True;
    property OnFileTab: TNotifyEvent read FOnFileTab write FOnFileTab;
  end;

  { TTyRibbon publishes TTyCustomRibbon's properties; everything lives in TTyCustomRibbon. }
  TTyRibbon = class(TTyCustomRibbon)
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
    property Images;
    property ImagesWidth;
    property OnGetImageIndex;
    property TabHeight;
    property TabsClosable;
    property CloseButton;
    property OnTabClose;
    property OnChange;
    property OnChanging;
    property OnReorder;
    property Align;
    property Anchors;
    property ActivePageIndex;
    property Minimized;
    property FileTab;
    property FileTabCaption;
    property FileTabWidth;
    property Backstage;
    property ShowCollapseButton;
    property KeyTips;
    property OnFileTab;
  end;

  { One ribbon tab page — hosts groups. }
  TTyCustomRibbonPage = class(TTyCustomControl)
  private
    FCaption: TCaption;
    FContext: string;
    // Group-overflow (F3): the trailing groups that don't fit collapse into a "more" popup.
    FVisualGroups: array of TTyCustomRibbonGroup;   // groups in stable left-to-right (visual) order
    FMoreBtn: TTyButton;                       // the "»" overflow button
    FPopup: TTyPopupSurface;                    // hosts the overflow groups while open
    FOverflowFrom: Integer;                     // FVisualGroups index where the overflow set begins
    FInLayout: Boolean;
    FCaptured: Boolean;
    FMovingGroups: Boolean;                     // the overflow fly-out is borrowing or returning groups
    procedure SetCaption(const AValue: TCaption);
    procedure SetContext(const AValue: string);
    procedure CaptureGroups;
    { Keep FVisualGroups in step with the groups the page really has: a group freed, moved away
      or added after the capture. The capture is taken once, so without these a freed group was
      still laid out and painted, and an added one sat on top of the first. }
    procedure AdoptGroup(AGroup: TTyCustomRibbonGroup);
    procedure DropGroup(AGroup: TComponent);
    { Show or hide a group on the page's own account (see TTyCustomRibbonGroup.FOverflowed). }
    procedure PageShowGroup(AGroup: TTyCustomRibbonGroup; AVisible, AOverflowed: Boolean);
    procedure LayoutOverflow;
    procedure EnsureMoreButton;
    procedure MoreClick(Sender: TObject);
    procedure OverflowPopupClosed(Sender: TObject);
    { Draw the between-group dividers in the GAPS the groups leave (BorderSpacing.Right), on the
      page surface -- where no group's child windows reach, so overflowing content cannot cover
      a divider. This is why the divider is a PAGE concern, not a group one. }
    procedure DrawGroupDividers(P: TTyPainter; APPI: Integer);
  protected
    procedure SetParent(AParent: TWinControl); override;
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    procedure InsertControl(AControl: TControl; Index: Integer); override;
    procedure RemoveControl(AControl: TControl); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    property Caption: TCaption read FCaption write SetCaption;
    { When non-empty, this page is a CONTEXTUAL tab: shown only while its host ribbon's
      context of this name is active (TTyRibbon.ShowContext/HideContext). Empty = a
      normal always-visible tab. }
    property Context: string read FContext write SetContext;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property Visible default False;
  end;

  { TTyRibbonPage publishes TTyCustomRibbonPage's properties; everything lives in TTyCustomRibbonPage. }
  TTyRibbonPage = class(TTyCustomRibbonPage)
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
    property Caption;
    property Context;
  end;

  TTyRibbonLauncherEvent = procedure(Sender: TTyCustomRibbonGroup) of object;

  { A labelled group box inside a ribbon page. }
  TTyCustomRibbonGroup = class(TTyCustomControl)
  private
    FCaption: TCaption;
    FShowCaption: Boolean;
    FShowDialogLauncher: Boolean;
    FOnDialogLauncher: TTyRibbonLauncherEvent;
    { True while the page keeps this group hidden for lack of room. Such a group comes back
      when room does; a group the application hid stays hidden. }
    FOverflowed: Boolean;
    FPageSetsVisible: Boolean;
    procedure SetCaption(const AValue: TCaption);
    procedure SetShowCaption(AValue: Boolean);
    procedure SetShowDialogLauncher(AValue: Boolean);
    { The launcher arrow's client rect (device px) — computed from the current size,
      NOT cached from the last Paint, so the hit-test works before the first paint. }
    function LauncherRectPx: TRect;
  protected
    function GetStyleTypeKey: string; override;
    procedure AdjustClientRect(var ARect: TRect); override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure SetVisible(Value: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    { Size the group's width to its content: the rightmost edge of any hosted command control
      plus a right margin that clears the divider. Call after adding controls at runtime (the
      Office behaviour: the group fits its buttons, so a divider never has to be hand-tuned to
      match). A plain one-shot Width set -- unlike LCL AutoSize it cannot re-enter the page's
      overflow layout, so there is no ChangeBounds loop. }
    procedure FitToContent;
    property Caption: TCaption read FCaption write SetCaption;
    { Show the bottom caption band (the group name). False = the content fills the full
      height and no caption/launcher is drawn (a caption-less group). }
    property ShowCaption: Boolean read FShowCaption write SetShowCaption default True;
    { Show a small dialog-launcher arrow in the bottom-right of the caption band. }
    property ShowDialogLauncher: Boolean read FShowDialogLauncher write SetShowDialogLauncher default False;
    property OnDialogLauncher: TTyRibbonLauncherEvent read FOnDialogLauncher write FOnDialogLauncher;
    property Align default alLeft;
  end;

  { TTyRibbonGroup publishes TTyCustomRibbonGroup's properties; everything lives in TTyCustomRibbonGroup. }
  TTyRibbonGroup = class(TTyCustomRibbonGroup)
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
    property Caption;
    property ShowCaption;
    property ShowDialogLauncher;
    property OnDialogLauncher;
    property Align;
  end;

const
  TyRibbonCaptionBand = 18;   // logical px, the group's bottom title strip
  { The ribbon's total height in logical px (tab strip + group band). Classic default; a
    modern-density theme seeds a taller --ribbon-height for bigger buttons + caption. }
  TyRibbonDefaultHeight = 118;

{ Pure geometry: the content rect (device px, (0,0)-local) a group hosts controls in
  = the full client minus the bottom caption band (scaled from APadBottomPx). }
function TyRibbonGroupContentRect(AWidthPx, AHeightPx, ACaptionBandPx: Integer): TRect;

{ Pure overflow decision: given each group's natural width (device px) left->right and
  the available band width, return how many TRAILING groups (lowest priority = last)
  must collapse to a fixed ACollapsedPx button so the row fits. 0 = all fit; N (all) =
  even fully collapsed it doesn't fit. Headless-testable. }
function TyRibbonOverflowCount(const ANaturalWidths: array of Integer;
  AAvailPx, ACollapsedPx: Integer): Integer;

{ The collapse/expand button rect (device px, (0,0)-local): an ATabHpx square at the RIGHT
  end of the tab strip. Empty when the client is too narrow to hold it. Headless-testable. }
function TyRibbonCollapseRect(AClientWpx, ATabHpx: Integer): TRect;

{ How many LEADING groups (device-px widths, left-to-right) fit in AAvailPx before the row
  overflows — always at least 1 (the first group shows even if it alone overflows). The rest
  are the overflow set that collapses into the "more" popup. Headless-testable. }
function TyRibbonVisibleGroupCount(const AWidths: array of Integer; AAvailPx: Integer): Integer;

implementation

uses
  LCLIntf, tyControls.StrConsts;

// ---------------------------------------------------------------------------
// Pure geometry
// ---------------------------------------------------------------------------
function TyRibbonGroupContentRect(AWidthPx, AHeightPx, ACaptionBandPx: Integer): TRect;
begin
  if ACaptionBandPx < 0 then ACaptionBandPx := 0;
  if ACaptionBandPx > AHeightPx then ACaptionBandPx := AHeightPx;
  Result := Rect(0, 0, AWidthPx, AHeightPx - ACaptionBandPx);
end;

function TyRibbonOverflowCount(const ANaturalWidths: array of Integer;
  AAvailPx, ACollapsedPx: Integer): Integer;
var
  N, I, Collapse, Total: Integer;
begin
  N := Length(ANaturalWidths);
  if ACollapsedPx < 0 then ACollapsedPx := 0;
  // Try collapsing the last 0, 1, 2 ... groups until the row fits.
  for Collapse := 0 to N do
  begin
    Total := 0;
    for I := 0 to N - 1 do
      if I < N - Collapse then
        Total := Total + ANaturalWidths[I]   // full width
      else
        Total := Total + ACollapsedPx;        // collapsed to a button
    if Total <= AAvailPx then
      Exit(Collapse);
  end;
  Result := N;   // even all-collapsed overflows
end;

function TyRibbonCollapseRect(AClientWpx, ATabHpx: Integer): TRect;
begin
  if (AClientWpx <= 0) or (ATabHpx <= 0) or (ATabHpx > AClientWpx) then
    Exit(Rect(0, 0, 0, 0));
  Result := Rect(AClientWpx - ATabHpx, 0, AClientWpx, ATabHpx);
end;

function TyRibbonVisibleGroupCount(const AWidths: array of Integer; AAvailPx: Integer): Integer;
var
  i, total: Integer;
begin
  Result := 0;
  total := 0;
  for i := 0 to High(AWidths) do
  begin
    // Stop once adding this group would overflow — but always keep at least one.
    if (Result > 0) and (total + AWidths[i] > AAvailPx) then Exit;
    Inc(total, AWidths[i]);
    Inc(Result);
  end;
end;

// ===========================================================================
// TTyCustomRibbon
// ===========================================================================
constructor TTyCustomRibbon.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FActiveContexts := TStringList.Create;
  FActiveContexts.CaseSensitive := False;
  { #177: the Alt key-tips listen to the application, before the focused control -- they took
    over the form's KeyPreview and OnKeyDown, so a handler the form set afterwards turned them
    off. }
  if Assigned(Application) then
  begin
    Application.AddOnKeyDownBeforeHandler(@AppKeyDown, False);
    Application.AddOnDeactivateHandler(@AppDeactivate, False);
  end;
  Align := alTop;
  // Tab strip (TabHeight) + a group band tall enough for a large button + caption.
  // The total height follows the --ribbon-height token (classic 118; a modern-density
  // theme seeds a taller band). Absent token => 118, byte-identical to the old constant.
  Width := 600;
  Height := ActiveController.Metric('--ribbon-height', TyRibbonDefaultHeight);
  FExpandedHeight := Height;   // restored height if Minimized is set before any resize
  FShowFileTab := False;
  FFileTabCaption := 'File';
  FFileTabWidth := 52;
  FFileTabWidthExplicit := False;   // follow --ribbon-file-tab-width until a host pins it
  FShowCollapseBtn := True;
  FKeyTips := True;
  TabStop := True;
end;

destructor TTyCustomRibbon.Destroy;
begin
  FDestroying := True;
  if Assigned(Application) then Application.RemoveAllHandlersOfObject(Self);
  FreeAndNil(FAltTimer);
  FActiveContexts.Free;
  inherited Destroy;   // pages owned by the form are freed normally
end;

function TTyCustomRibbon.GetStyleTypeKey: string;
begin
  Result := 'TyRibbon';
end;

function TTyCustomRibbon.PageCount: Integer;
begin
  Result := Length(FPages);
end;

// The tab strip enumerates only the VISIBLE pages (context-active or context-less).
function TTyCustomRibbon.GetTabCount: Integer;
begin
  Result := Length(FVisible);
end;

function TTyCustomRibbon.GetTabCaption(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < Length(FVisible)) then
    Result := FPages[FVisible[AIndex]].Caption
  else
    Result := '';
end;

function TTyCustomRibbon.GetPage(AIndex: Integer): TTyCustomRibbonPage;
begin
  if (AIndex >= 0) and (AIndex < Length(FPages)) then
    Result := FPages[AIndex]
  else
    Result := nil;
end;

// ActivePageIndex is the VISIBLE tab index (= the page index when no context hides a
// page); map it to the page object.
function TTyCustomRibbon.GetActivePage: TTyCustomRibbonPage;
begin
  if (FTabIndex >= 0) and (FTabIndex < Length(FVisible)) then
    Result := FPages[FVisible[FTabIndex]]
  else
    Result := nil;
end;

procedure TTyCustomRibbon.SetActivePage(AValue: TTyCustomRibbonPage);
var
  I: Integer;
begin
  for I := 0 to High(FVisible) do
    if FPages[FVisible[I]] = AValue then
    begin
      ActivePageIndex := I;   // the VISIBLE index
      Exit;
    end;
end;

function TTyCustomRibbon.PageVisible(APageIdx: Integer): Boolean;
begin
  Result := (FPages[APageIdx].Context = '') or IsContextActive(FPages[APageIdx].Context);
end;

procedure TTyCustomRibbon.RebuildVisible;
var
  I: Integer;
begin
  SetLength(FVisible, 0);
  for I := 0 to High(FPages) do
    if PageVisible(I) then
    begin
      SetLength(FVisible, Length(FVisible) + 1);
      FVisible[High(FVisible)] := I;
    end;
end;

// Show the page at VISIBLE index AVisIdx; hide every other page (context-hidden pages
// are hidden here too, since they are never the shown one).
procedure TTyCustomRibbon.ShowOnlyVisible(AVisIdx: Integer);
var
  I, ActivePageIdx: Integer;
begin
  if (AVisIdx >= 0) and (AVisIdx < Length(FVisible)) then
    ActivePageIdx := FVisible[AVisIdx]
  else
    ActivePageIdx := -1;
  for I := 0 to High(FPages) do
  begin
    // csNoDesignVisible BEFORE Visible (the Visible change triggers the design-time
    // re-eval) — see [[designer-internal-subcontrol-leak]].
    if I = ActivePageIdx then
      FPages[I].ControlStyle := FPages[I].ControlStyle - [csNoDesignVisible]
    else
      FPages[I].ControlStyle := FPages[I].ControlStyle + [csNoDesignVisible];
    FPages[I].Visible := (I = ActivePageIdx);
  end;
  Invalidate;
end;

procedure TTyCustomRibbon.ReconcileVisibleFrom(AOldActive: TTyCustomRibbonPage; AFireChange: Boolean);
var
  I, NewIdx: Integer;
begin
  RebuildVisible;
  // Follow the SAME active page object where possible (comparison only — AOldActive may
  // be a just-freed pointer, which is safe to compare but never dereferenced).
  NewIdx := -1;
  if AOldActive <> nil then
    for I := 0 to High(FVisible) do
      if FPages[FVisible[I]] = AOldActive then begin NewIdx := I; Break; end;
  if NewIdx < 0 then
  begin
    // The active page became hidden/removed: keep the same tab POSITION, clamped to the
    // new visible range (matches TTyPageControl's clamp-to-last on active removal).
    NewIdx := FTabIndex;
    if NewIdx > High(FVisible) then NewIdx := High(FVisible);
    if (NewIdx < 0) and (Length(FVisible) > 0) then NewIdx := 0;
  end;
  if Length(FVisible) = 0 then NewIdx := -1;
  FTabIndex := NewIdx;
  ShowOnlyVisible(FTabIndex);
  TabsChanged;
  if AFireChange and (GetActivePage <> AOldActive) and Assigned(OnChange) then
    OnChange(Self);
end;

procedure TTyCustomRibbon.DoSelectTab(AIndex: Integer);
begin
  ShowOnlyVisible(AIndex);
end;

procedure TTyCustomRibbon.DoReorderTabs(AFromIndex, AToIndex: Integer);
var
  Moved: TTyCustomRibbonPage;
  FromPage, ToPage, I: Integer;
begin
  // The header engine reorders by VISIBLE index; map both ends to page indices, move
  // within FPages, then rebuild the visible list.
  if (AFromIndex < 0) or (AFromIndex > High(FVisible)) then Exit;
  if (AToIndex < 0) or (AToIndex > High(FVisible)) then Exit;
  if AFromIndex = AToIndex then Exit;
  FromPage := FVisible[AFromIndex];
  ToPage := FVisible[AToIndex];
  Moved := FPages[FromPage];
  if FromPage < ToPage then
    for I := FromPage to ToPage - 1 do FPages[I] := FPages[I + 1]
  else
    for I := FromPage downto ToPage + 1 do FPages[I] := FPages[I - 1];
  FPages[ToPage] := Moved;
  RebuildVisible;
end;

procedure TTyCustomRibbon.RegisterPage(APage: TTyCustomRibbonPage);
var
  I: Integer;
  OldActive: TTyCustomRibbonPage;
begin
  for I := 0 to High(FPages) do
    if FPages[I] = APage then Exit;   // idempotent
  OldActive := GetActivePage;         // BEFORE appending (append keeps old indices valid)
  SetLength(FPages, Length(FPages) + 1);
  FPages[High(FPages)] := APage;
  { Ask to hear about the page's destruction ourselves: Notification(opRemove) reaches us on
    its own only when we share its owner, so a page owned by anything else (or by nothing)
    would be freed while still in FPages, and the next caption lookup reads a dead object. }
  APage.FreeNotification(Self);
  APage.Controller := Self.Controller;
  ReconcileVisibleFrom(OldActive, False);   // no OnChange on add
end;

procedure TTyCustomRibbon.UnregisterPage(APage: TTyCustomRibbonPage; AFree: Boolean);
var
  Idx, J: Integer;
  OldActive: TTyCustomRibbonPage;
begin
  Idx := -1;
  for J := 0 to High(FPages) do
    if FPages[J] = APage then begin Idx := J; Break; end;
  if Idx < 0 then Exit;
  OldActive := GetActivePage;         // capture BEFORE mutating FPages
  for J := Idx to High(FPages) - 1 do FPages[J] := FPages[J + 1];
  SetLength(FPages, Length(FPages) - 1);
  APage.RemoveFreeNotification(Self);   // the other half of RegisterPage's
  if AFree and (APage <> nil) then
    APage.Free;
  ReconcileVisibleFrom(OldActive, True);    // fires OnChange when the active page moved
end;

procedure TTyCustomRibbon.RemoveTabData(AIndex: Integer);
begin
  // AIndex is a VISIBLE tab index (the header engine's space).
  if (AIndex >= 0) and (AIndex < Length(FVisible)) then
    UnregisterPage(FPages[FVisible[AIndex]], True);
end;

procedure TTyCustomRibbon.RemovePage(AIndex: Integer);
begin
  RemoveTabData(AIndex);
end;

function TTyCustomRibbon.AddPage(const ACaption: string): TTyRibbonPage;
var
  PageOwner: TComponent;
begin
  if Owner <> nil then PageOwner := Owner else PageOwner := Self;
  Result := TTyRibbonPage.Create(PageOwner);
  Result.Caption := ACaption;
  Result.Parent := Self;     // SetParent -> RegisterPage
end;

function TTyCustomRibbon.IsContextActive(const AName: string): Boolean;
begin
  Result := (AName <> '') and (FActiveContexts.IndexOf(AName) >= 0);
end;

procedure TTyCustomRibbon.ShowContext(const AName: string);
var
  OldActive: TTyCustomRibbonPage;
begin
  if (AName = '') or IsContextActive(AName) then Exit;
  OldActive := GetActivePage;
  FActiveContexts.Add(AName);
  ReconcileVisibleFrom(OldActive, True);
end;

procedure TTyCustomRibbon.HideContext(const AName: string);
var
  Idx: Integer;
  OldActive: TTyCustomRibbonPage;
begin
  Idx := FActiveContexts.IndexOf(AName);
  if Idx < 0 then Exit;
  OldActive := GetActivePage;
  FActiveContexts.Delete(Idx);
  ReconcileVisibleFrom(OldActive, True);
end;

procedure TTyCustomRibbon.PageContextChanged;
begin
  ReconcileVisibleFrom(GetActivePage, True);
end;

procedure TTyCustomRibbon.SetMinimized(AValue: Boolean);
begin
  if FMinimized = AValue then Exit;
  FMinimized := AValue;
  { While a form is read, Height is the one the form stored and TabHeight may not have been
    read yet (a descendant can publish Minimized first): Loaded collapses the band. }
  if csLoading in ComponentState then Exit;
  if FMinimized then
  begin
    FExpandedHeight := Height;                          // remember the full height
    Height := MulDiv(TabHeight, Font.PixelsPerInch, 96); // collapse to just the tab strip
  end
  else if FExpandedHeight > 0 then
    Height := FExpandedHeight;                 // restore the group band
  Invalidate;
end;

function TTyCustomRibbon.FileTabWidthPx: Integer;
begin
  Result := MulDiv(GetFileTabWidth, Font.PixelsPerInch, 96);
end;

function TTyCustomRibbon.DesignTabClicksEnabled: Boolean;
begin
  Result := True;
end;

function TTyCustomRibbon.HeaderLeftInset: Integer;
begin
  if FShowFileTab then Result := FileTabWidthPx else Result := 0;
end;

function TTyCustomRibbon.HeaderRightToLeft: Boolean;
begin
  Result := False;   // see the declaration: the ribbon's own chrome is not mirrored yet
end;

function TTyCustomRibbon.HeaderTabPosition: TTabPosition;
begin
  Result := tpTop;   // see the declaration: the ribbon's own chrome is pinned to the top
end;

function TTyCustomRibbon.HeaderMultiLine: Boolean;
begin
  Result := False;   // see the declaration: the ribbon's own chrome is one row tall
end;

procedure TTyCustomRibbon.AdjustClientRect(var ARect: TRect);
var
  ppi: Integer;
begin
  inherited AdjustClientRect(ARect);   // reserves the tab-strip band on top
  // Reserve the ribbon's own frame (+ a small bottom gap) so the active page and its group
  // caption band don't paint OVER the ribbon's left/right/bottom border — the group names
  // and dialog-launcher were covering the bottom edge line.
  ppi := Font.PixelsPerInch;
  Inc(ARect.Left,  MulDiv(1, ppi, 96));
  Dec(ARect.Right, MulDiv(1, ppi, 96));
  // Reserve just the frame so the active page (windowed) can't paint over the bottom border,
  // but keep it MINIMAL (2px) so the border reads as a single line right under the group band
  // rather than a wide surface strip. (Runtime-verified: page bottom lands above the border.)
  Dec(ARect.Bottom, MulDiv(2, ppi, 96));
  if ARect.Bottom < ARect.Top then ARect.Bottom := ARect.Top;
end;

procedure TTyCustomRibbon.SetShowFileTab(AValue: Boolean);
begin
  if FShowFileTab = AValue then Exit;
  FShowFileTab := AValue;
  Realign;      // the header shifts by the File-tab inset
  Invalidate;
end;

procedure TTyCustomRibbon.SetFileTabCaption(const AValue: TCaption);
begin
  if FFileTabCaption = AValue then Exit;
  FFileTabCaption := AValue;
  Invalidate;
end;

procedure TTyCustomRibbon.SetFileTabWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  FFileTabWidthExplicit := True;   // even if equal to the fallback, the host meant to pin it
  if FFileTabWidth = AValue then Exit;
  FFileTabWidth := AValue;
  Realign;
  Invalidate;
end;

function TTyCustomRibbon.GetFileTabWidth: Integer;
begin
  if FFileTabWidthExplicit then
    Result := FFileTabWidth
  else
    Result := ActiveController.Metric('--ribbon-file-tab-width', 52);
end;

procedure TTyCustomRibbon.SetBackstage(AValue: TTyCustomRibbonBackstage);
begin
  if FBackstage = AValue then Exit;
  if FBackstage <> nil then FBackstage.RemoveFreeNotification(Self);
  FBackstage := AValue;
  if FBackstage <> nil then FBackstage.FreeNotification(Self);
end;

procedure TTyCustomRibbon.SetShowCollapseButton(AValue: Boolean);
begin
  if FShowCollapseBtn = AValue then Exit;
  FShowCollapseBtn := AValue;
  Invalidate;
end;

function TTyCustomRibbon.CollapseRectPx: TRect;
begin
  if not FShowCollapseBtn then Exit(Rect(0, 0, 0, 0));
  Result := TyRibbonCollapseRect(ClientWidth, MulDiv(TabHeight, Font.PixelsPerInch, 96));
end;

{ Draw the collapse/expand chevron at the right of the tab strip: an up chevron when the
  ribbon is expanded (click to collapse), a down chevron when minimized (click to expand).
  It was a shafted arrow (tgArrowUp / Down) for want of an upward chevron in the glyph set. }
procedure TTyCustomRibbon.DrawCollapseButton;
var
  P: TTyPainter;
  S: TTyStyleSet;
  R: TRect;
  g: TTyGlyphKind;
begin
  R := CollapseRectPx;
  if R.Right <= R.Left then Exit;
  S := ActiveController.Model.ResolveStyle('TyTab', '', []);
  if FMinimized then g := tgChevronDown else g := tgChevronUp;
  P := TTyPainter.Create;
  try
    P.BeginPaint(Canvas, R, Font.PixelsPerInch);
    TyDrawChevron(P, ActiveController, Rect(0, 0, R.Right - R.Left, R.Bottom - R.Top), g, S.TextColor);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

{ Draw the accent File tab in the reserved left inset (its own small paint pass, sized
  to the tab rect so it does not blit over the base's tab-strip drawing). }
procedure TTyCustomRibbon.DrawFileTab;
var
  P: TTyPainter;
  S: TTyStyleSet;
  ppi, w, h, fs: Integer;
begin
  if not FShowFileTab then Exit;
  ppi := Font.PixelsPerInch;
  w := FileTabWidthPx;
  h := MulDiv(TabHeight, ppi, 96);
  if (w <= 0) or (h <= 0) then Exit;
  S := PartStyle('TyButton', 'primary', TyStatesUnlessDisabled(Self, []), False);   // font (#113), disabled (#118)
  fs := S.FontSize; if fs <= 0 then fs := 9;
  P := TTyPainter.Create;
  try
    P.BeginPaint(Canvas, Rect(0, 0, w, h), ppi);
    if tpBackground in S.Present then
      P.FillBackground(Rect(0, 0, w, h), S.Background, 0);
    P.DrawText(Rect(0, 0, w, h), FFileTabCaption, S.FontName, fs, S.FontWeight,
      S.TextColor, taCenter, tlCenter, True);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

{ Show the active page's group band in a transient flyout just below the tab strip
  (used while Minimized). The real page control is temporarily re-parented into the
  popup so its live command buttons keep working; closing restores it to the ribbon. }
procedure TTyCustomRibbon.ShowFlyout;
var
  pg: TTyCustomRibbonPage;
  stripH, bandHpx: Integer;
  tl: TPoint;
begin
  pg := GetActivePage;
  if (pg = nil) or not FMinimized then Exit;
  if FFlyout = nil then
  begin
    FFlyout := TTyPopupSurface.CreateNew(Self);
    FFlyout.StyleKey := 'TyRibbon';
    FFlyout.OnPopupClose := @FlyoutClosed;
  end;
  stripH := MulDiv(TabHeight, Font.PixelsPerInch, 96);
  bandHpx := FExpandedHeight - stripH;             // the expanded group-band height
  if bandHpx < stripH then bandHpx := MulDiv(90, Font.PixelsPerInch, 96);
  tl := ClientToScreen(Point(0, stripH));          // just below the tab strip
  FFlyout.AdoptContent(pg);
  FFlyout.ShowAt(Rect(tl.x, tl.y, tl.x + Width, tl.y + bandHpx));
end;

procedure TTyCustomRibbon.FlyoutClosed(Sender: TObject);
begin
  // The popup already released the page back to the ribbon; re-lay the (minimized) band.
  if not (csDestroying in ComponentState) then
    Realign;
end;

// ---------------------------------------------------------------------------
// KeyTips (Alt access-key overlay)
// ---------------------------------------------------------------------------
procedure TTyCustomRibbon.SetKeyTips(AValue: Boolean);
begin
  if FKeyTips = AValue then Exit;
  FKeyTips := AValue;
  if not FKeyTips then HideKeyTips;
end;

procedure TTyCustomRibbon.RebuildKeyTipKeys;
var
  caps: array of string;
  keys: TKeyTipArray;
  i, n, off: Integer;
begin
  { #177: the File tab takes its key first, from its own caption (F, mostly) -- it had none. }
  n := GetTabCount;
  off := Ord(FShowFileTab);
  SetLength(caps, n + off);
  if FShowFileTab then caps[0] := FFileTabCaption;
  for i := 0 to n - 1 do
    caps[i + off] := GetTabCaption(i);
  keys := TyAssignKeyTips(caps);
  if FShowFileTab then FFileKeyTip := keys[0] else FFileKeyTip := '';
  SetLength(FKeyTipKeys, n);
  for i := 0 to n - 1 do
    FKeyTipKeys[i] := keys[i + off];
end;

procedure TTyCustomRibbon.ShowKeyTips;
begin
  if not FKeyTips then Exit;
  RebuildKeyTipKeys;
  FKeyTipsActive := True;
  Invalidate;
end;

procedure TTyCustomRibbon.HideKeyTips;
begin
  if not FKeyTipsActive then Exit;
  FKeyTipsActive := False;
  Invalidate;
end;

procedure TTyCustomRibbon.ToggleKeyTips;
begin
  if FKeyTipsActive then HideKeyTips else ShowKeyTips;
end;

{ #177: the application hands every key-down to this before the focused control, for whichever
  form is active; only the ribbon's own form's are KeyTip keys. }
procedure TTyCustomRibbon.AppKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  frm: TCustomForm;
begin
  if FDestroying or (csDesigning in ComponentState) then Exit;
  frm := GetParentForm(Self);
  if (frm = nil) or (Screen.ActiveCustomForm <> frm) then Exit;
  KeyTipKeyDown(Key, Shift);
end;

{ #177: Office's rule. A TAP of Alt -- down and up with nothing between -- shows or hides the
  KeyTips, on the release; Alt held with another key (a mnemonic, Alt+Tab) is that key's and shows
  none. They toggled on every Alt key-down, so the auto-repeat of a held Alt made them flicker,
  and Alt+S pressed the S tab's KeyTip. The KeyTip letters themselves are plain keys. }
procedure TTyCustomRibbon.KeyTipKeyDown(var Key: Word; Shift: TShiftState);
var
  i: Integer;
  ch: Char;
begin
  if not FKeyTips then Exit;
  if Key = VK_MENU then
  begin
    if (Shift * [ssShift, ssCtrl] = []) and not FAltHeld then
    begin
      FAltHeld := True;
      FAltChord := False;
      if FAltTimer = nil then
      begin
        FAltTimer := TTimer.Create(nil);
        FAltTimer.Interval := 25;
        FAltTimer.OnTimer := @AltWatchTick;
      end;
      FAltTimer.Enabled := True;
    end;
    Key := 0;
    Exit;
  end;
  if FAltHeld then
  begin
    FAltChord := True;
    if FKeyTipsActive then HideKeyTips;
    Exit;
  end;
  if not FKeyTipsActive then Exit;
  if Key = VK_ESCAPE then begin HideKeyTips; Key := 0; Exit; end;
  if (Shift * [ssAlt, ssCtrl] = []) and (Key >= Ord('0')) and (Key <= Ord('Z')) then
  begin
    ch := UpCase(Chr(Key));
    if (FFileKeyTip <> '') and (UpCase(FFileKeyTip[1]) = ch) then
    begin
      HideKeyTips;
      Key := 0;
      OpenFileTab;
      Exit;
    end;
    for i := 0 to High(FKeyTipKeys) do
      if (FKeyTipKeys[i] <> '') and (UpCase(FKeyTipKeys[i][1]) = ch) then
      begin
        ActivePageIndex := i;
        HideKeyTips;
        Key := 0;
        Exit;
      end;
  end;
end;

procedure TTyCustomRibbon.AltReleased;
begin
  if not FAltHeld then Exit;
  FAltHeld := False;
  if FAltTimer <> nil then FAltTimer.Enabled := False;
  if not FAltChord then ToggleKeyTips;
end;

procedure TTyCustomRibbon.AltWatchTick(Sender: TObject);
begin
  if GetKeyState(VK_MENU) >= 0 then AltReleased;   { the high bit off: Alt is up }
end;

{ #177: KeyTips do not outlive the window -- after Alt+Tab they stayed up. }
procedure TTyCustomRibbon.AppDeactivate(Sender: TObject);
begin
  FAltHeld := False;
  if FAltTimer <> nil then FAltTimer.Enabled := False;
  HideKeyTips;
end;

procedure TTyCustomRibbon.OpenFileTab;
var
  Frm: TCustomForm;
begin
  // The File tab opens the backstage and/or fires OnFileTab -- it does NOT switch pages.
  if FBackstage <> nil then
  begin
    Frm := GetParentForm(Self);
    if Frm <> nil then
      FBackstage.ShowOver(Frm, Top);   // cover everything below the title bar
  end;
  if Assigned(FOnFileTab) then FOnFileTab(Self);
end;

procedure TTyCustomRibbon.DrawKeyTips;
var
  P: TTyPainter;
  chipS: TTyStyleSet;
  i, cw, bx, by: Integer;
  hr: TRect;
  key: string;
begin
  if not FKeyTipsActive then Exit;
  if Length(FKeyTipKeys) <> GetTabCount then RebuildKeyTipKeys;
  chipS := ActiveController.Model.ResolveStyle('TyButton', 'primary', TyStatesUnlessDisabled(Self, []));   // #118
  P := TTyPainter.Create;
  try
    P.BeginPaint(Canvas, Rect(0, 0, ClientWidth, ClientHeight), Font.PixelsPerInch);
    cw := P.Scale(15);
    if FShowFileTab and (FFileKeyTip <> '') then
    begin
      { #177: the File tab's chip, in its own box. }
      hr := Rect(0, 0, FileTabWidthPx, MulDiv(TabHeight, Font.PixelsPerInch, 96));
      bx := (hr.Left + hr.Right) div 2 - cw div 2;
      by := hr.Bottom - P.Scale(2) - cw;
      if tpBackground in chipS.Present then
        P.FillBackground(Rect(bx, by, bx + cw, by + cw), chipS.Background, 3);
      P.DrawText(Rect(bx, by, bx + cw, by + cw), FFileKeyTip, chipS.FontName, 8,
        chipS.FontWeight, chipS.TextColor, taCenter, tlCenter, False);
    end;
    for i := 0 to GetTabCount - 1 do
    begin
      if i > High(FKeyTipKeys) then Break;
      key := FKeyTipKeys[i];
      if key = '' then Continue;
      hr := HeaderRectShifted(i);                 // tab rect (device px)
      bx := (hr.Left + hr.Right) div 2 - cw div 2;
      by := hr.Bottom - P.Scale(2) - cw;          // a small chip near the tab's bottom
      if tpBackground in chipS.Present then
        P.FillBackground(Rect(bx, by, bx + cw, by + cw), chipS.Background, 3);   // the radius is LOGICAL
      P.DrawText(Rect(bx, by, bx + cw, by + cw), key, chipS.FontName, 8,
        chipS.FontWeight, chipS.TextColor, taCenter, tlCenter, False);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomRibbon.Paint;
begin
  inherited Paint;   // base draws the tab strip (shifted right by HeaderLeftInset) + frame
  DrawFileTab;
  DrawCollapseButton;
  DrawKeyTips;
end;

procedure TTyCustomRibbon.CreateWnd;
begin
  inherited CreateWnd;
end;

procedure TTyCustomRibbon.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  w, h: Integer;
  Frm: TCustomForm;
  R: TRect;
begin
  if FKeyTipsActive then HideKeyTips;   // any click dismisses the KeyTip overlay
  if FShowFileTab and (Button = mbLeft) then
  begin
    w := FileTabWidthPx;
    h := MulDiv(TabHeight, Font.PixelsPerInch, 96);
    if (X >= 0) and (X < w) and (Y >= 0) and (Y < h) then
    begin
      // Swallow the click (don't call the base tab hit-test): the File tab switches no page.
      OpenFileTab;
      Exit;
    end;
  end;
  // Collapse/expand chevron at the right of the strip toggles Minimized.
  if (Button = mbLeft) and FShowCollapseBtn then
  begin
    R := CollapseRectPx;
    if (R.Right > R.Left) and (X >= R.Left) and (X < R.Right) and
       (Y >= R.Top) and (Y < R.Bottom) then
    begin
      Minimized := not Minimized;
      Exit;
    end;
  end;
  // Double-clicking a tab (anywhere in the header band, past the File tab) toggles Minimized.
  // Not at design time: with design tab clicks enabled, a designer double-click on a tab
  // would collapse the ribbon instead of just selecting -- switching pages is the only
  // gesture the designer pass-through is for.
  if (Button = mbLeft) and (ssDouble in Shift) and not (csDesigning in ComponentState) then
  begin
    h := MulDiv(TabHeight, Font.PixelsPerInch, 96);
    if (Y >= 0) and (Y < h) and (X >= HeaderLeftInset) then
    begin
      Minimized := not Minimized;
      Exit;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);   // base does the tab hit-test + selection
  // While Minimized, a single click on a tab flies the active page's band out below the strip.
  if FMinimized and (Button = mbLeft) and not (ssDouble in Shift) then
  begin
    h := MulDiv(TabHeight, Font.PixelsPerInch, 96);
    R := CollapseRectPx;
    if (Y >= 0) and (Y < h) and (X >= HeaderLeftInset) and
       ((R.Right <= R.Left) or (X < R.Left)) then
      ShowFlyout;
  end;
end;

procedure TTyCustomRibbon.SetController(AValue: TTyCustomStyleController);
var
  I: Integer;
begin
  inherited SetController(AValue);
  for I := 0 to High(FPages) do
    if FPages[I] <> nil then
      FPages[I].Controller := AValue;
end;

procedure TTyCustomRibbon.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FBackstage) then
    FBackstage := nil;
  if FDestroying then Exit;
  if (Operation = opRemove) and (AComponent is TTyCustomRibbonPage) then
    UnregisterPage(TTyCustomRibbonPage(AComponent), False);
end;

procedure TTyCustomRibbon.Loaded;
var
  collapsed: Integer;
begin
  inherited Loaded;
  // Build the visible-tab list from the streamed pages (each self-registered during
  // streaming), anchoring the active tab on the first visible page.
  ReconcileVisibleFrom(nil, False);
  if FPendingTabIndex <> -1 then
  begin
    SetTabIndex(FPendingTabIndex);
    FPendingTabIndex := -1;
  end;
  { A Minimized read from the form collapses here, against the final TabHeight, whichever was
    read first. A ribbon saved minimised stored its COLLAPSED height, so the expanded one is not
    in the form: expanding falls back to the theme's ribbon height (what a new ribbon gets)
    rather than to the strip it was saved as. A form that gives the full height keeps it. }
  if FMinimized then
  begin
    collapsed := MulDiv(TabHeight, Font.PixelsPerInch, 96);
    if Height > collapsed then
      FExpandedHeight := Height
    else
      FExpandedHeight := ActiveController.Metric('--ribbon-height', TyRibbonDefaultHeight);
    Height := collapsed;
  end;
  Invalidate;
end;

// ===========================================================================
// TTyCustomRibbonPage
// ===========================================================================
constructor TTyCustomRibbonPage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls, csDesignFixedBounds,
    csNoDesignVisible, csNoFocus];
  Align := alClient;
  Visible := False;
  FCaption := '';
end;

function TTyCustomRibbonPage.GetStyleTypeKey: string;
begin
  Result := 'TyRibbon';
end;

procedure TTyCustomRibbonPage.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  if Parent <> nil then
    Parent.Invalidate;   // the tab label changed — re-lay the host strip
end;

procedure TTyCustomRibbonPage.SetContext(const AValue: string);
begin
  if FContext = AValue then Exit;
  FContext := AValue;
  // A changed Context may show/hide this page as a tab — ask the host to re-lay.
  if (Parent <> nil) and (Parent is TTyCustomRibbon) then
    TTyCustomRibbon(Parent).PageContextChanged;
end;

procedure TTyCustomRibbonPage.SetParent(AParent: TWinControl);
var
  Old: TWinControl;
begin
  Old := Parent;
  inherited SetParent(AParent);
  { LEAVING a ribbon is as much a page-list event as joining one (the TTyCustomTabSheet rule):
    a page moved to another ribbon, or taken out of this one, must leave the list, or the old
    ribbon goes on counting it, drawing its tab and handing it out from Pages[]. Two exceptions:
    while either side is being torn down (the free path is the FreeNotification RegisterPage
    asked for, and the old host may be half-destroyed), and the ribbon's OWN fly-out -- a
    minimised ribbon lends its active page to a popup it owns (ShowFlyout -> AdoptContent) and
    takes it back on close; the page never stops being that ribbon's. }
  if (Old <> AParent) and (Old is TTyCustomRibbon)
     and not ((AParent is TTyPopupSurface) and (AParent.Owner = Old))
     and not (csDestroying in ComponentState)
     and not (csDestroying in Old.ComponentState) then
    TTyCustomRibbon(Old).UnregisterPage(Self, False);
  if (AParent <> nil) and (AParent is TTyCustomRibbon) then
    TTyCustomRibbon(AParent).RegisterPage(Self);
end;

procedure TTyCustomRibbonPage.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    // Show the form photo (image theme) / opaque parent (solid) so a transparent ribbon
    // surface reveals the backdrop instead of a white hole.
    if not FillSharpBackdrop(P, Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top)) then
      TyFillParentBg(Self, P, Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top), S);
    // Fill the surface only — NO border. The ribbon's own frame already draws the outer
    // border; a page border here would DOUBLE the edge in the empty area (where no group
    // covers it), making it look thicker than where groups sit. (Reported.)
    if tpBackground in S.Present then
      P.FillBackground(Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top),
        S.Background, 0);
    // Between-group dividers, drawn in the gaps on the page surface (see DrawGroupDividers).
    DrawGroupDividers(P, APPI);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomRibbonPage.DrawGroupDividers(P: TTyPainter; APPI: Integer);
var
  i, x, y1, y2, w: Integer;
  g, nx: TTyCustomRibbonGroup;
  divS: TTyStyleSet;
  divFill: TTyFill;
begin
  if Length(FVisualGroups) < 2 then Exit;
  divS := ActiveController.Model.ResolveStyle('TyRibbonGroup', '', []);
  if (not (tpBorderColor in divS.Present)) or (divS.BorderWidth <= 0) then Exit;
  w := P.Scale(divS.BorderWidth);
  if w < 1 then w := 1;
  divFill := Default(TTyFill);
  divFill.Kind := tfkSolid;
  divFill.Color := divS.BorderColor;
  for i := 0 to High(FVisualGroups) - 1 do
  begin
    g := FVisualGroups[i];
    nx := FVisualGroups[i + 1];
    if (g = nil) or (nx = nil) or (not g.Visible) or (not nx.Visible) then Continue;
    { Centre of the gap between this group's right edge and the next group's left edge -- the
      BorderSpacing.Right band no group window covers. Coordinates are page-client relative,
      which is exactly the painter's local frame (BeginPaint got ClientRect). }
    x := (g.BoundsRect.Right + nx.BoundsRect.Left) div 2 - (w div 2);
    y1 := g.BoundsRect.Top + P.Scale(4);
    y2 := g.BoundsRect.Bottom - P.Scale(4);
    if y2 > y1 then
      P.FillBackground(Rect(x, y1, x + w, y2), divFill, 0);
  end;
end;

procedure TTyCustomRibbonPage.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomRibbonPage.AlignControls(AControl: TControl; var ARect: TRect);
begin
  inherited AlignControls(AControl, ARect);   // first pass lays the alLeft groups
  LayoutOverflow;                             // then apply overflow collapse (page owns layout)
end;

procedure TTyCustomRibbonPage.CaptureGroups;
var
  i, j, n, maxLeft: Integer;
  tmp: TTyCustomRibbonGroup;
begin
  n := 0;
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyCustomRibbonGroup then Inc(n);
  if n = 0 then Exit;
  // Capture only once the groups have actually been laid out (distinct Lefts). Before the
  // first layout every Left is 0 and CHILD order is the REVERSE of the visual order, so a
  // premature capture would scramble the group order.
  maxLeft := 0;
  for i := 0 to ControlCount - 1 do
    if (Controls[i] is TTyCustomRibbonGroup) and (Controls[i].Left > maxLeft) then
      maxLeft := Controls[i].Left;
  if (n > 1) and (maxLeft = 0) then Exit;
  SetLength(FVisualGroups, n);
  j := 0;
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyCustomRibbonGroup then
    begin
      FVisualGroups[j] := TTyCustomRibbonGroup(Controls[i]);
      FVisualGroups[j].FreeNotification(Self);   // freed later, even from the fly-out: DropGroup
      Inc(j);
    end;
  // Insertion sort by current Left -> stable left-to-right (visual) order.
  for i := 1 to n - 1 do
  begin
    tmp := FVisualGroups[i];
    j := i - 1;
    while (j >= 0) and (FVisualGroups[j].Left > tmp.Left) do
    begin FVisualGroups[j + 1] := FVisualGroups[j]; Dec(j); end;
    FVisualGroups[j + 1] := tmp;
  end;
  FCaptured := True;
end;

procedure TTyCustomRibbonPage.EnsureMoreButton;
begin
  if FMoreBtn <> nil then Exit;
  FMoreBtn := TTyButton.Create(Self);
  FMoreBtn.Parent := Self;
  { 溢出角标不进 Tab 序。它只在分组放不下时才出现,是随窗口宽度来来去去的 —— 一个
    忽有忽无的 tab stop 比没有更难用。TTyButton 默认是 tab stop,这里显式关掉。 }
  FMoreBtn.TabStop := False;
  FMoreBtn.Caption := '»';
  FMoreBtn.Hint := rsRibbonMoreGroups;   { #68: was a Chinese literal no catalogue could reach }
  FMoreBtn.ShowHint := True;
  FMoreBtn.OnClick := @MoreClick;
end;

procedure TTyCustomRibbonPage.LayoutOverflow;
var
  i, n, x, moreW, visCount, bandH, total, gap: Integer;
  widths: array of Integer;
  shown: array of TTyCustomRibbonGroup;   // the groups the application has not hidden, in visual order
  g: TTyCustomRibbonGroup;
begin
  if FInLayout then Exit;
  if (FPopup <> nil) and FPopup.Visible then Exit;   // groups are in the popup; don't touch
  if not FCaptured then CaptureGroups;
  if Length(FVisualGroups) = 0 then
  begin
    if FMoreBtn <> nil then FMoreBtn.Visible := False;
    Exit;
  end;
  FInLayout := True;
  try
    bandH := ClientHeight;
    moreW := MulDiv(30, Font.PixelsPerInch, 96);
    gap := MulDiv(9, Font.PixelsPerInch, 96);   // inter-group gap; the page draws the divider in it
    { A group the application hid takes no room and is left hidden; one this layout hid for lack
      of room is still a candidate. }
    SetLength(shown, Length(FVisualGroups));
    n := 0;
    for i := 0 to High(FVisualGroups) do
    begin
      g := FVisualGroups[i];
      g.Align := alNone;   // page owns the layout from here
      if g.Visible or g.FOverflowed then
      begin
        shown[n] := g;
        Inc(n);
      end;
    end;
    SetLength(widths, n);
    total := 0;
    { widths[i] is each group's FOOTPRINT = its own width + the trailing gap. This layout sets
      alNone + explicit bounds (bypassing BorderSpacing), so the gap has to be added here, and
      it leaves the band the page paints the group dividers into (DrawGroupDividers). }
    for i := 0 to n - 1 do
    begin widths[i] := shown[i].Width + gap; Inc(total, widths[i]); end;
    if total <= ClientWidth then
    begin
      visCount := n;
      if FMoreBtn <> nil then FMoreBtn.Visible := False;
    end
    else
    begin
      visCount := TyRibbonVisibleGroupCount(widths, ClientWidth - moreW);
      EnsureMoreButton;
    end;
    x := 0;
    for i := 0 to n - 1 do
      if i < visCount then
      begin
        shown[i].SetBounds(x, 0, widths[i] - gap, bandH);   // real width (footprint - gap)
        PageShowGroup(shown[i], True, False);
        Inc(x, widths[i]);                                  // advance by the footprint
      end
      else
        PageShowGroup(shown[i], False, True);
    { Where the fly-out starts taking groups (MoreClick). }
    FOverflowFrom := Length(FVisualGroups);
    for i := 0 to High(FVisualGroups) do
      if FVisualGroups[i].FOverflowed then
      begin
        FOverflowFrom := i;
        Break;
      end;
    if visCount < n then
    begin
      FMoreBtn.SetBounds(x, 0, moreW, bandH);
      FMoreBtn.Visible := True;
      FMoreBtn.BringToFront;
    end;
  finally
    FInLayout := False;
  end;
end;

{ #382: hold a control's layout while groups move out of it or back. Each move was a layout pass
  of its own (and each pass runs LayoutOverflow); held, it lays out once, when the hold comes
  off. Not on a control being destroyed: nothing there is laid out again. }
function HoldLayout(AControl: TWinControl): Boolean;
begin
  Result := (AControl <> nil) and not (csDestroying in AControl.ComponentState);
  if Result then AControl.DisableAlign;
end;

procedure TTyCustomRibbonPage.MoreClick(Sender: TObject);
var
  i, x, bandH: Integer;
  tl: TPoint;
  g: TTyCustomRibbonGroup;
  held: Boolean;
begin
  if (FOverflowFrom < 0) or (FOverflowFrom >= Length(FVisualGroups)) then Exit;
  if FPopup = nil then
  begin
    FPopup := TTyPopupSurface.CreateNew(Self);
    FPopup.StyleKey := 'TyRibbon';
    FPopup.OnPopupClose := @OverflowPopupClosed;
  end;
  bandH := ClientHeight;
  x := 0;
  { #382: the page's layout held until the fly-out is up. Each group leaving was a page layout
    pass, and each pass's LayoutOverflow -- the fly-out not up yet -- hid again the groups already
    moved into it: only the last one showed. Held, the page lays out once, with the fly-out up,
    and LayoutOverflow leaves the fly-out's groups alone. }
  held := HoldLayout(Self);
  try
    FMovingGroups := True;
    try
      for i := FOverflowFrom to High(FVisualGroups) do
      begin
        g := FVisualGroups[i];
        if not g.FOverflowed then Continue;   // one the application hid stays hidden
        g.Parent := FPopup;                   // move the overflow groups into the flyout
        g.Align := alNone;
        g.SetBounds(x, 0, g.Width, bandH);
        PageShowGroup(g, True, True);         // shown in the fly-out, still overflowed on the page
        Inc(x, g.Width);
      end;
    finally
      FMovingGroups := False;
    end;
    if x > 0 then
    begin
      tl := FMoreBtn.ClientToScreen(Point(0, FMoreBtn.Height));
      FPopup.ShowAt(Rect(tl.x, tl.y, tl.x + x, tl.y + bandH));
    end;
  finally
    if held then EnableAlign;
  end;
end;

procedure TTyCustomRibbonPage.OverflowPopupClosed(Sender: TObject);
var
  i: Integer;
  g: TTyCustomRibbonGroup;
  held: Boolean;
begin
  { #382: the page's layout held while the groups come back -- taken with the first one, so a
    close that brings nothing back (the fly-out's deactivation can close it twice) is no pass
    at all -- and the layout below done under it: the page lays out once, at the end, not after
    every group and once more. }
  held := False;
  try
    FMovingGroups := True;
    try
      for i := 0 to High(FVisualGroups) do
      begin
        g := FVisualGroups[i];
        if g.Parent <> FPopup then Continue;
        if not held then held := HoldLayout(Self);
        { #382: hidden BEFORE it goes back. It went back still showing: on the page, for a
          moment, at the place it held in the fly-out. Hidden the way the page hides a group with
          no room, so LayoutOverflow may show it again; one the application hid while it was in
          the fly-out is left as the application left it. }
        if g.Visible then PageShowGroup(g, False, True);
        g.Parent := Self;
      end;
    finally
      FMovingGroups := False;
    end;
    LayoutOverflow;
  finally
    if held then EnableAlign;
  end;
end;

procedure TTyCustomRibbonPage.AdoptGroup(AGroup: TTyCustomRibbonGroup);
var
  i: Integer;
begin
  for i := 0 to High(FVisualGroups) do
    if FVisualGroups[i] = AGroup then Exit;
  SetLength(FVisualGroups, Length(FVisualGroups) + 1);   // a group added later goes last
  FVisualGroups[High(FVisualGroups)] := AGroup;
  AGroup.FreeNotification(Self);
end;

procedure TTyCustomRibbonPage.DropGroup(AGroup: TComponent);
var
  i, j: Integer;
begin
  for i := 0 to High(FVisualGroups) do
    if FVisualGroups[i] = AGroup then
    begin
      for j := i to High(FVisualGroups) - 1 do
        FVisualGroups[j] := FVisualGroups[j + 1];
      SetLength(FVisualGroups, Length(FVisualGroups) - 1);
      if i < FOverflowFrom then Dec(FOverflowFrom);
      Exit;
    end;
end;

procedure TTyCustomRibbonPage.PageShowGroup(AGroup: TTyCustomRibbonGroup; AVisible, AOverflowed: Boolean);
begin
  AGroup.FOverflowed := AOverflowed;
  AGroup.FPageSetsVisible := True;
  try
    AGroup.Visible := AVisible;
  finally
    AGroup.FPageSetsVisible := False;
  end;
end;

procedure TTyCustomRibbonPage.InsertControl(AControl: TControl; Index: Integer);
begin
  inherited InsertControl(AControl, Index);
  { Before the capture the group is picked up with the others (CaptureGroups). }
  if (AControl is TTyCustomRibbonGroup) and FCaptured and not FMovingGroups then
    AdoptGroup(TTyCustomRibbonGroup(AControl));
end;

procedure TTyCustomRibbonPage.RemoveControl(AControl: TControl);
begin
  if not FMovingGroups then DropGroup(AControl);
  inherited RemoveControl(AControl);
end;

procedure TTyCustomRibbonPage.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then DropGroup(AComponent);
end;

// ===========================================================================
// TTyCustomRibbonGroup
// ===========================================================================
constructor TTyCustomRibbonGroup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls, csNoFocus];
  Align := alLeft;
  Width := 96;        // fallback; a host sets a real width (.lfm) or calls FitToContent
  FCaption := '';
  FShowCaption := True;
  FShowDialogLauncher := False;
end;

function TTyCustomRibbonGroup.GetStyleTypeKey: string;
begin
  Result := 'TyRibbonGroup';
end;

procedure TTyCustomRibbonGroup.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Invalidate;
end;

procedure TTyCustomRibbonGroup.SetShowCaption(AValue: Boolean);
begin
  if FShowCaption = AValue then Exit;
  FShowCaption := AValue;
  Realign;      // the reserved caption band changed -> re-lay hosted controls
  Invalidate;
end;

procedure TTyCustomRibbonGroup.SetVisible(Value: Boolean);
begin
  if not FPageSetsVisible then FOverflowed := False;   // the application's say: it sticks
  inherited SetVisible(Value);
end;

procedure TTyCustomRibbonGroup.SetShowDialogLauncher(AValue: Boolean);
begin
  if FShowDialogLauncher = AValue then Exit;
  FShowDialogLauncher := AValue;
  Invalidate;
end;

procedure TTyCustomRibbonGroup.AdjustClientRect(var ARect: TRect);
begin
  inherited AdjustClientRect(ARect);
  // No right reservation for a divider any more: the divider lives in the BorderSpacing.Right
  // gap the page paints (DrawGroupDividers), outside this group's client, so children cannot
  // reach it however wide they grow.
  if not FShowCaption then Exit;   // caption-less group: content fills the full height
  // Reserve the bottom caption band so hosted command controls sit above the title.
  Dec(ARect.Bottom, MulDiv(ActiveController.Metric('--ribbon-caption-band-height', TyRibbonCaptionBand), Font.PixelsPerInch, 96));
  // Guard a group shorter than the caption band: never invert the rect.
  if ARect.Bottom < ARect.Top then ARect.Bottom := ARect.Top;
end;

procedure TTyCustomRibbonGroup.FitToContent;
var
  i, r, maxR, want: Integer;
  c: TControl;
begin
  { Rightmost edge of any visible hosted control + an 8px right margin that clears the divider
    RenderTo draws at the group's right edge. Setting Width re-flows the alLeft groups once (the
    next group slides over); it does not re-enter here, so there is no resize loop. }
  maxR := 0;
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if not c.Visible then Continue;
    r := c.Left + c.Width;
    if r > maxR then maxR := r;
  end;
  if maxR <= 0 then Exit;   { nothing hosted yet -> keep the current width }
  { A small right margin so content is not flush to the group edge; the inter-group divider +
    its breathing room live in BorderSpacing.Right (drawn by the page), not here. }
  want := maxR + MulDiv(4, Font.PixelsPerInch, 96);
  if want <> Width then Width := want;
end;

procedure TTyCustomRibbonGroup.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  W, H, bandPx: Integer;
  capRect: TRect;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    W := ARect.Right - ARect.Left;
    H := ARect.Bottom - ARect.Top;
    bandPx := MulDiv(ActiveController.Metric('--ribbon-caption-band-height', TyRibbonCaptionBand), APPI, 96);

    // Fill the OPAQUE parent (ribbon page) surface first, so the group's transparent bg
    // shows the page — not the Win10 DWM glass (which blurs the caption + washes it white
    // on deactivate). This is why group names looked faint and vanished when unfocused.
    TyFillParentBg(Self, P, Rect(0, 0, W, H), S);
    // Group background (usually transparent/surface) via the resolved style.
    if tpBackground in S.Present then
      P.FillBackground(Rect(0, 0, W, H), S.Background, S.BorderRadius);

    { The between-groups divider is NOT drawn here any more. A group is a windowed control and
      its command buttons are child windows the OS clips to the group's OWN edge -- so a button
      painted flush right would sit ON TOP of a divider drawn at the group's edge, no matter how
      the client rect is inset (AdjustClientRect does not shrink the OS clip on Win32). The
      divider is now drawn by TTyRibbonPage in the GAP between adjacent groups (see
      DrawGroupDividers), where no group's children can reach it. }

    // Caption band (name + optional dialog launcher) — only when ShowCaption.
    if FShowCaption then
    begin
      if FCaption <> '' then
      begin
        capRect := Rect(P.Scale(2), H - bandPx, W - P.Scale(2), H);
        P.DrawText(capRect, FCaption, S.FontName, ResolveFontSize(S), S.FontWeight,
          S.TextColor, taCenter, tlCenter, True);
      end;
      // Small Office-style dialog launcher (diagonal arrow) in the bottom-right corner.
      if FShowDialogLauncher then
        P.DrawGlyph(Rect(W - P.Scale(13), H - P.Scale(13), W - P.Scale(3), H - P.Scale(3)),
          tgDialogLauncher, S.TextColor, 1, 0);
    end;

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomRibbonGroup.Paint;
begin
  // Paint the FULL bounds (ClientRect would exclude the reserved caption band, misplacing
  // the caption band Y on any widgetset where GetClientRect honors AdjustClientRect).
  RenderTo(Canvas, Rect(0, 0, Width, Height), Font.PixelsPerInch);
end;

function TTyCustomRibbonGroup.LauncherRectPx: TRect;
var
  bandPx: Integer;
begin
  if (not FShowDialogLauncher) or (not FShowCaption) then Exit(Rect(0, 0, 0, 0));
  bandPx := MulDiv(ActiveController.Metric('--ribbon-caption-band-height', TyRibbonCaptionBand), Font.PixelsPerInch, 96);
  Result := Rect(ClientWidth - bandPx, ClientHeight - bandPx, ClientWidth, ClientHeight);
end;

procedure TTyCustomRibbonGroup.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  R: TRect;
begin
  inherited MouseDown(Button, Shift, X, Y);
  R := LauncherRectPx;
  if (Button = mbLeft) and FShowDialogLauncher and Assigned(FOnDialogLauncher) and
     (R.Right > R.Left) and
     (X >= R.Left) and (X < R.Right) and (Y >= R.Top) and (Y < R.Bottom) then
    FOnDialogLauncher(Self);
end;

initialization
  RegisterClass(TTyRibbon);
  RegisterClass(TTyRibbonPage);
  RegisterClass(TTyRibbonGroup);
end.
