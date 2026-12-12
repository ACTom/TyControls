unit tyControls.RelativePanel;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, LCLType,
  tyControls.Types, tyControls.Base, tyControls.Controller, tyControls.Panel;

type
  { A single relative-layout rule flag. A child's rule set is a SET of these;
    the solver reads them to compute the child's Left/Top from siblings + parent.

      Sibling-relative POSITION (place this child just past that sibling, offset by spacing):
        trRightOf   — this child's LEFT edge = sibling.Right + spacing
        trLeftOf    — this child's RIGHT edge = sibling.Left - spacing (so Left = that - Width)
        trBelow     — this child's TOP edge = sibling.Bottom + spacing
        trAbove     — this child's BOTTOM edge = sibling.Top - spacing (so Top = that - Height)

      Sibling EDGE-ALIGN (share an edge with that sibling, no spacing):
        traAlignLeftOf   — this.Left  = sibling.Left
        traAlignRightOf  — this.Right = sibling.Right (Left = sibling.Right - Width)
        traAlignTopOf    — this.Top   = sibling.Top
        traAlignBottomOf — this.Bottom= sibling.Bottom (Top = sibling.Bottom - Height)

      PARENT-ALIGN (pin to the parent's content edge):
        traAlignParentLeft / Right / Top / Bottom

      CENTERING (in the parent):
        traCenterHorizontal / traCenterVertical / traCenterInParent (= both) }
  TTyRelativeRule = (
    trRightOf, trLeftOf, trBelow, trAbove,
    traAlignLeftOf, traAlignRightOf, traAlignTopOf, traAlignBottomOf,
    traAlignParentLeft, traAlignParentRight, traAlignParentTop, traAlignParentBottom,
    traCenterHorizontal, traCenterVertical, traCenterInParent);
  TTyRelativeRules = set of TTyRelativeRule;

  { The four rules that reference a SIBLING for horizontal position/edge. }
  { The four rules that reference a SIBLING for vertical position/edge. }

  { A resolved rule set for ONE item: its own desired size, the set of rule flags,
    and the sibling it anchors to (a control id; -1 = no sibling / parent-only rules).
    Used both by the control (keyed by TControl) and the pure solver (keyed by an
    integer id so the solver is testable with no controls at all). }
  TTyRelativeItem = record
    Id: Integer;        // this item's own id (>= 0). Unique within the items array.
    W, H: Integer;      // this item's desired width/height (kept as-is by the solver)
    Rules: TTyRelativeRules;
    AnchorId: Integer;  // the sibling this item's sibling-rules reference (-1 = none)
  end;
  TTyRelativeItemArray = array of TTyRelativeItem;

  { The solved position of ONE item (its computed Left/Top; W/H are unchanged). }
  TTyRelativePos = record
    Left, Top: Integer;
  end;
  TTyRelativePosArray = array of TTyRelativePos;

{ --- Pure, headless-tested relative-layout solver -------------------------------- }

{ Solve the relative layout for AItems inside AParent (the content rect: usually the
  padded interior), separating siblings by ASpacing px on the position rules.

  For each item it returns a resolved (Left, Top). Rules are applied in this precedence
  (later wins within an axis, matching Android/WinUI): start at the parent origin, then
  parent-align, then center, then sibling edge-align, then sibling position.

  DETERMINISTIC and CYCLE-SAFE:
    * Items are placed in DEPENDENCY (topological) order: an item that references a
      sibling is solved AFTER that sibling, so the sibling's box is already known.
    * A dependency CYCLE (A anchors B, B anchors A) cannot be ordered — every item still
      in a cycle is placed at the parent origin (its parent-align/center rules still apply;
      only its unresolvable sibling rules are dropped). Never infinite-loops.
    * An AnchorId that matches no item id is treated as NO sibling (the sibling rules for
      that item are ignored; parent/center rules still apply).

  The result array is parallel to AItems (same length, same order).

  This is the solver of the code-only rule sets (SetRules). The panel itself now lays out with
  TyRelativeLayout below, which takes several siblings per child and stretches; this one stays
  for code that calls it. }
function TyRelativeSolve(const AItems: TTyRelativeItemArray; const AParent: TRect;
  ASpacing: Integer): TTyRelativePosArray;

type
  { #473. The sibling rules of VCL's TRelativePanel, each naming a sibling of its own. }
  TTyRelativeSibling = (rsAbove, rsBelow, rsLeftOf, rsRightOf,
    rsAlignLeftWith, rsAlignRightWith, rsAlignTopWith, rsAlignBottomWith,
    rsAlignHorizontalCenterWith, rsAlignVerticalCenterWith);
  TTyRelativeSiblings = set of TTyRelativeSibling;
  { #473. The panel rules (VCL's AlignLeftWithPanel ... AlignVerticalCenterWithPanel). }
  TTyRelativePanelAlign = (rpaLeft, rpaRight, rpaTop, rpaBottom,
    rpaHorizontalCenter, rpaVerticalCenter);
  TTyRelativePanelAligns = set of TTyRelativePanelAlign;

  { #473. One child as TyRelativeLayout sees it: its box now, and its rules. Siblings[r] is the
    INDEX (in the node array) of the sibling rule r names, -1 for none. KeepSize: the child sizes
    itself (AutoSize) and is never stretched. Min/Max: its size constraints (0 = none); a
    stretch is held to them, so the box the solver gives is the box the child really gets and a
    sibling placed against it lands next to the child, not next to the size asked for. }
  TTyRelativeNode = record
    Left, Top, Width, Height: Integer;
    Siblings: array[TTyRelativeSibling] of Integer;
    PanelAlign: TTyRelativePanelAligns;
    KeepSize: Boolean;
    MinWidth, MaxWidth, MinHeight, MaxHeight: Integer;
  end;
  TTyRelativeNodes = array of TTyRelativeNode;
  TTyRelativeBoxes = array of TRect;   // Left, Top, Right, Bottom

{ #473. Lay out ANodes inside APanel (the content rect); ASpacing is the gap the four position
  rules (Above, Below, LeftOf, RightOf) leave to their sibling. The result is parallel to ANodes.

  VCL's TRelativePanel, rule for rule (Vcl.WinXCtrls, AlignControlsToPanel and
  AlignControlsToSibling). Each axis on its own; on the horizontal one, in this order, each step
  overriding the position the one before gave:
    1. the panel: AlignLeftWithPanel and AlignRightWithPanel together STRETCH the child across
       the panel; one of them alone puts it against that edge; then AlignHorizontalCenterWith-
       Panel centres it in the panel (the centre wins over the panel edges);
    2. sibling edges: AlignLeftWith with AlignRightWith stretches from the one sibling's left to
       the other's right; AlignLeftWith with AlignRightWithPanel stretches from the sibling's left
       to the panel's right, AlignRightWith with AlignLeftWithPanel from the panel's left to the
       sibling's right; alone, each puts the child's edge against the sibling's;
    3. position: LeftOf (before RightOf, which it beats) puts the child before / after its
       sibling, ASpacing apart -- it only moves the child, it never stretches it;
    4. AlignHorizontalCenterWith centres it on its sibling, last of all.
  An axis no rule touches keeps the child where it is. The vertical axis is the same with
  Top / Bottom, Above (before Below) and the vertical centres.

  A stretch never makes the child vanish: one that would come out 0 or narrower leaves the child
  its own size at the start edge; a KeepSize child is never stretched; the stretched size is held
  to Min/Max. (Two deliberate differences from VCL, which this library calls out in
  relativepanel.md: the panel centre is the centre of the content rect -- VCL leaves the padding
  out of it -- and a circle of references is broken instead of raising.)

  Each axis is ordered on its own: a sibling is laid out on an axis before the children whose
  rules on that axis refer to it (so a label centred down on an edit that sits right of the label
  is no circle). A circle of references on one axis cannot be ordered: the first child of it (in
  array order) loses its sibling rules on that axis, which breaks the circle, and the rest follow
  it. A reference to no node, or to the node itself, counts as none. }
function TyRelativeLayout(const ANodes: TTyRelativeNodes; const APanel: TRect;
  ASpacing: Integer): TTyRelativeBoxes;

type
  TTyCustomRelativePanel = class;

  { #473. A child's rules, in the form file. VCL's TRelativePanelControlItem: Control is the
    child; each sibling rule names a sibling (a control on the same panel), each panel rule is a
    Boolean. The panel keeps one item per child: dropping a control on the panel adds one,
    freeing the control removes it. A control moved to another parent keeps its item, which then
    does nothing until it comes back (#174). }
  TTyRelativePanelControlItem = class(TCollectionItem, IObjInspInterface)
  private
    FControl: TControl;
    FSiblings: array[TTyRelativeSibling] of TControl;
    FPanelAlign: TTyRelativePanelAligns;
    { Rules whose sibling was freed. They do nothing; GetRules still reports them, as the
      code API always has. Not streamed. }
    FOrphans: TTyRelativeSiblings;
    procedure SetControl(AValue: TControl);
    function GetSibling(AIndex: Integer): TControl;
    procedure SetSibling(AIndex: Integer; AValue: TControl);
    function GetPanelAlign(AIndex: Integer): Boolean;
    procedure SetPanelAlign(AIndex: Integer; AValue: Boolean);
  protected
    function GetDisplayName: string; override;
    function Panel: TTyCustomRelativePanel;
  public
    procedure Assign(Source: TPersistent); override;
    { IObjInspInterface: items come and go with the panel's children, not by hand. }
    function AllowAdd: Boolean;
    function AllowDelete: Boolean;
    { Whether the item carries any rule. }
    function HasRules: Boolean;
    { Drop every rule (the control then stays where it is put). }
    procedure ClearRules;
    { The sibling ARule names (nil for none). }
    function SiblingOf(ARule: TTyRelativeSibling): TControl;
  published
    property Control: TControl read FControl write SetControl;
    property Above: TControl index Ord(rsAbove) read GetSibling write SetSibling;
    property Below: TControl index Ord(rsBelow) read GetSibling write SetSibling;
    property LeftOf: TControl index Ord(rsLeftOf) read GetSibling write SetSibling;
    property RightOf: TControl index Ord(rsRightOf) read GetSibling write SetSibling;
    property AlignLeftWith: TControl index Ord(rsAlignLeftWith) read GetSibling write SetSibling;
    property AlignRightWith: TControl index Ord(rsAlignRightWith) read GetSibling write SetSibling;
    property AlignTopWith: TControl index Ord(rsAlignTopWith) read GetSibling write SetSibling;
    property AlignBottomWith: TControl index Ord(rsAlignBottomWith) read GetSibling write SetSibling;
    property AlignHorizontalCenterWith: TControl index Ord(rsAlignHorizontalCenterWith)
      read GetSibling write SetSibling;
    property AlignVerticalCenterWith: TControl index Ord(rsAlignVerticalCenterWith)
      read GetSibling write SetSibling;
    property AlignLeftWithPanel: Boolean index Ord(rpaLeft)
      read GetPanelAlign write SetPanelAlign default False;
    property AlignRightWithPanel: Boolean index Ord(rpaRight)
      read GetPanelAlign write SetPanelAlign default False;
    property AlignTopWithPanel: Boolean index Ord(rpaTop)
      read GetPanelAlign write SetPanelAlign default False;
    property AlignBottomWithPanel: Boolean index Ord(rpaBottom)
      read GetPanelAlign write SetPanelAlign default False;
    property AlignHorizontalCenterWithPanel: Boolean index Ord(rpaHorizontalCenter)
      read GetPanelAlign write SetPanelAlign default False;
    property AlignVerticalCenterWithPanel: Boolean index Ord(rpaVerticalCenter)
      read GetPanelAlign write SetPanelAlign default False;
  end;

  { #473. The panel's items, one per child (VCL's TRelativePanelControlCollection). }
  TTyRelativePanelControlCollection = class(TOwnedCollection, IObjInspInterface)
  private
    function GetItem(AIndex: Integer): TTyRelativePanelControlItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    function Add: TTyRelativePanelControlItem;
    function IndexOf(AControl: TControl): Integer;
    function ItemOf(AControl: TControl): TTyRelativePanelControlItem;
    function AllowAdd: Boolean;
    function AllowDelete: Boolean;
    property Items[AIndex: Integer]: TTyRelativePanelControlItem read GetItem; default;
  end;

type
  { TTyRelativePanel — an anchor-to-sibling relative-layout container.

    Descends from TTyCustomPanel (reuses the 'TyPanel' typeKey; NO new .tycss — the themed
    frame/border/radius/padding all come from TyPanel). Hosts arbitrary design/code
    child controls. #473: each child's rules are an item of ControlCollection, set in the
    Object Inspector and kept in the form file -- VCL's TRelativePanel rules, several siblings
    per child, and a child constrained on both edges of an axis stretches. The code API of
    before (SetRules(child, rules[, anchor]) and the rest) writes the same items.

    It lays out with the pure TyRelativeLayout whenever LCL aligns the panel (a resize, a child
    added or resized) and after any rule change. A child with no rules at all is left where it
    is; on an axis none of its rules touch, a ruled child stays where it is too. }
  TTyCustomRelativePanel = class(TTyCustomPanel)
  private
    FControlCollection: TTyRelativePanelControlCollection;
    FSpacing: Integer;        // px between siblings on the position rules
    FSpacingExplicit: Boolean;// True once a host/.lfm pins Spacing; False = follow --spacing
    FInLayout: Boolean;       // reentrancy guard (SetBounds -> Resize -> PerformLayout)
    FInAutoSize: Boolean;     // inside DoAutoSize: the rules wait for the panel's new size
    function GetSpacing: Integer;
    procedure SetSpacing(AValue: Integer);
    procedure SetControlCollection(AValue: TTyRelativePanelControlCollection);
    function ContentRect: TRect;   // interior after theme padding, in client coords
    { The item of AControl, made when it has none and ACreate. }
    function ItemFor(AControl: TControl; ACreate: Boolean): TTyRelativePanelControlItem;
  protected
    procedure Resize; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { #473: a control dropped on the panel gets its item. One taken off keeps it (#174). }
    procedure CMControlChange(var Message: TCMControlChange); message CM_CONTROLCHANGE;
    { #473: LCL aligning the panel -- a child resized, added, a caption grown -- lays out the
      rules again, so a child sized by its content keeps its siblings beside it. }
    procedure AlignControls(AControl: TControl; var RemainingClientRect: TRect); override;
    { AutoSize, as VCL's TRelativePanel: the children move together to the content's top-left
      and the panel takes the size of their extent, then the rules are laid out once. }
    procedure DoAutoSize; override;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function GetStyleTypeKey: string; override;
    { #473: a child changed size (LCL tells its parent through AdjustSize, also on a form not
      yet shown, where aligning waits): the children placed against it follow at once. }
    procedure AdjustSize; override;

    { Assign (or replace) the rule set for AControl. AAnchor is the SIBLING control the
      sibling-relative rules (RightOf/LeftOf/Above/Below/AlignLeftOf/…) reference; pass
      nil when only parent/center rules are used. AControl must be a child of this panel.
      Re-runs the layout. Passing an empty rule set clears the child's rules (it then
      keeps its own position). #473: writes AControl's item of ControlCollection -- every
      sibling rule of the set names AAnchor; traCenterInParent sets both panel centres. }
    procedure SetRules(AControl: TControl; ARules: TTyRelativeRules; AAnchor: TControl = nil);
    { The current rule set for AControl (empty set if it has none). #473: read from its item;
      a centre on the sibling (AlignHorizontalCenterWith / ...VerticalCenterWith) has no rule
      of the set and is left out. }
    function GetRules(AControl: TControl): TTyRelativeRules;
    { The current anchor sibling for AControl (nil if none / no rules). #473: with several
      siblings, the first in the order RightOf, LeftOf, Below, Above, AlignLeftWith,
      AlignRightWith, AlignTopWith, AlignBottomWith and the two centres. }
    function GetAnchor(AControl: TControl): TControl;
    { Remove AControl's rules entirely (it then keeps its own position). }
    procedure ClearRules(AControl: TControl);
    { Re-solve and reposition all ruled children. Called automatically on Resize and on
      every rule change; call manually after you move/resize children in code. }
    procedure PerformLayout;
    { Number of children that currently carry a rule set. Exposed for tests. }
    function RuledChildCount: Integer;
    { #473. The place of AControl's item in ControlCollection (-1 for none), and moving it. The
      order does not change the layout -- a sibling is always laid out before the children
      that refer to it -- only which child of a circle of references gives way. }
    function GetControlIndex(AControl: TControl): Integer;
    procedure SetControlIndex(AControl: TControl; AIndex: Integer);
    { Gap in LOGICAL px inserted between siblings on the position rules (RightOf/LeftOf/
      Above/Below); the layout scales it by the panel's PPI, like the padding beside it.
      Edge-align and parent-align rules are NOT offset by it. }
    property Spacing: Integer read GetSpacing write SetSpacing stored FSpacingExplicit;
    { #473. Every child's rules (see TTyRelativePanelControlItem). }
    property ControlCollection: TTyRelativePanelControlCollection read FControlCollection
      write SetControlCollection;
  end;

  { TTyRelativePanel publishes TTyCustomRelativePanel's properties; everything lives in TTyCustomRelativePanel. }
  TTyRelativePanel = class(TTyCustomRelativePanel)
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
    property Caption;
    property Alignment;
    property VerticalAlignment;
    property WordWrap;
    property ShowAccelChar;
    property DockSite;
    property UseDockManager;
    property OnDockDrop;
    property OnDockOver;
    property OnUnDock;
    property OnGetSiteInfo;
    property OnGetDockCaption;
    property OnStartDock;
    property OnEndDock;
    property Align;
    property Anchors;
    property Spacing;
    property ControlCollection;
  end;

implementation

const
  SiblingHRules = [trRightOf, trLeftOf, traAlignLeftOf, traAlignRightOf];
  SiblingVRules = [trBelow, trAbove, traAlignTopOf, traAlignBottomOf];
  AllSiblingRules = SiblingHRules + SiblingVRules;

{ --- Pure solver ----------------------------------------------------------------- }

{ Find the array INDEX of the item whose Id = AId, or -1. }
function IndexOfId(const AItems: TTyRelativeItemArray; AId: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(AItems) do
    if AItems[i].Id = AId then Exit(i);
end;

{ Does this item have any sibling rule whose anchor actually resolves to a real item?
  (An unknown anchor id, or no sibling rules, means it does NOT depend on a sibling.) }
function DependsOnSibling(const AItems: TTyRelativeItemArray; AIdx: Integer): Boolean;
begin
  Result := (AItems[AIdx].Rules * AllSiblingRules <> [])
    and (AItems[AIdx].AnchorId >= 0)
    and (IndexOfId(AItems, AItems[AIdx].AnchorId) >= 0)
    and (AItems[AIdx].AnchorId <> AItems[AIdx].Id);   // self-anchor never depends
end;

function TyRelativeSolve(const AItems: TTyRelativeItemArray; const AParent: TRect;
  ASpacing: Integer): TTyRelativePosArray;
var
  n, i, idx, anchorIdx, guard: Integer;
  placed: array of Boolean;
  inCycle: array of Boolean;   // True for items force-placed (their sibling rule is dropped)
  order: array of Integer;
  orderCount: Integer;
  progressed: Boolean;
  pW, pH: Integer;
  r: TTyRelativeRules;
  aPos: TTyRelativePos;
  aItem: TTyRelativeItem;

  { Is item AI ready to place? (No sibling dependency, or its sibling is already placed.) }
  function Ready(AI: Integer): Boolean;
  var ai2: Integer;
  begin
    if not DependsOnSibling(AItems, AI) then Exit(True);
    ai2 := IndexOfId(AItems, AItems[AI].AnchorId);
    Result := (ai2 >= 0) and placed[ai2];
  end;

begin
  n := Length(AItems);
  SetLength(Result, n);
  if n = 0 then Exit;

  pW := AParent.Right - AParent.Left;
  pH := AParent.Bottom - AParent.Top;

  SetLength(placed, n);
  SetLength(inCycle, n);
  SetLength(order, n);
  orderCount := 0;
  for i := 0 to n - 1 do
  begin
    placed[i] := False;
    inCycle[i] := False;
  end;

  { Topological ordering by repeated ready-sweeps. Each pass places every item whose
    sibling (if any) is already placed. If a full pass places NOTHING but items remain,
    the rest form a cycle (or chain into one) — force-place them at the parent origin in
    array order so the loop always terminates. }
  guard := 0;
  while (orderCount < n) and (guard <= n) do
  begin
    progressed := False;
    for i := 0 to n - 1 do
      if (not placed[i]) and Ready(i) then
      begin
        order[orderCount] := i;
        Inc(orderCount);
        placed[i] := True;
        progressed := True;
      end;
    Inc(guard);
    if not progressed then Break;   // remaining items are in a cycle
  end;
  { Force-place any still-unplaced (cycle) items in array order — their sibling rules are
    dropped (inCycle), but parent-align/center still apply below. }
  for i := 0 to n - 1 do
    if not placed[i] then
    begin
      order[orderCount] := i;
      Inc(orderCount);
      placed[i] := True;
      inCycle[i] := True;
    end;

  { Solve in dependency order. }
  for i := 0 to orderCount - 1 do
  begin
    idx := order[i];
    aItem := AItems[idx];
    r := aItem.Rules;

    { Base: parent content origin. }
    Result[idx].Left := AParent.Left;
    Result[idx].Top := AParent.Top;

    { Parent-align (each edge pins to the parent's corresponding content edge). }
    if traAlignParentLeft in r then
      Result[idx].Left := AParent.Left;
    if traAlignParentTop in r then
      Result[idx].Top := AParent.Top;
    if traAlignParentRight in r then
      Result[idx].Left := AParent.Right - aItem.W;
    if traAlignParentBottom in r then
      Result[idx].Top := AParent.Bottom - aItem.H;

    { Center (in parent). CenterInParent = both axes. }
    if (traCenterHorizontal in r) or (traCenterInParent in r) then
      Result[idx].Left := AParent.Left + (pW - aItem.W) div 2;
    if (traCenterVertical in r) or (traCenterInParent in r) then
      Result[idx].Top := AParent.Top + (pH - aItem.H) div 2;

    { Sibling rules — only when this item was placed in TOPOLOGICAL order (not a dropped
      cycle item) AND the anchor resolves to a REAL, already-placed item that is not this
      item itself. A cycle item's sibling rule is dropped entirely (inCycle) so it stays at
      the parent-origin/parent-align/center fallback and never chains off an unordered peer. }
    anchorIdx := IndexOfId(AItems, aItem.AnchorId);
    if (not inCycle[idx]) and (r * AllSiblingRules <> [])
       and (anchorIdx >= 0) and (anchorIdx <> idx) and placed[anchorIdx] then
    begin
      aPos := Result[anchorIdx];   // the anchor's resolved position
      { Horizontal sibling rules. Edge-align first, then position (position wins). }
      if traAlignLeftOf in r then
        Result[idx].Left := aPos.Left;
      if traAlignRightOf in r then
        Result[idx].Left := (aPos.Left + AItems[anchorIdx].W) - aItem.W;
      if trRightOf in r then
        Result[idx].Left := aPos.Left + AItems[anchorIdx].W + ASpacing;
      if trLeftOf in r then
        Result[idx].Left := aPos.Left - ASpacing - aItem.W;
      { Vertical sibling rules. }
      if traAlignTopOf in r then
        Result[idx].Top := aPos.Top;
      if traAlignBottomOf in r then
        Result[idx].Top := (aPos.Top + AItems[anchorIdx].H) - aItem.H;
      if trBelow in r then
        Result[idx].Top := aPos.Top + AItems[anchorIdx].H + ASpacing;
      if trAbove in r then
        Result[idx].Top := aPos.Top - ASpacing - aItem.H;
    end;
  end;
end;

{ --- TyRelativeLayout (#473) ------------------------------------------------------ }

function TyRelativeLayout(const ANodes: TTyRelativeNodes; const APanel: TRect;
  ASpacing: Integer): TTyRelativeBoxes;
const
  HRules: TTyRelativeSiblings = [rsLeftOf, rsRightOf, rsAlignLeftWith, rsAlignRightWith,
    rsAlignHorizontalCenterWith];
  VRules: TTyRelativeSiblings = [rsAbove, rsBelow, rsAlignTopWith, rsAlignBottomWith,
    rsAlignVerticalCenterWith];
var
  n, i: Integer;
  placed, broken: array of Boolean;
  bx: TTyRelativeBoxes;   // the boxes so far (nested functions cannot name the result)

  { The sibling rule ARule of node AI, as a node index, or -1 (none, invalid, or given up). }
  function Sib(AI: Integer; ARule: TTyRelativeSibling): Integer;
  begin
    Result := ANodes[AI].Siblings[ARule];
    if broken[AI] or (Result < 0) or (Result >= n) or (Result = AI) then Exit(-1);
  end;

  function Ready(AI: Integer; const ARules: TTyRelativeSiblings): Boolean;
  var
    rr: TTyRelativeSibling;
    s: Integer;
  begin
    for rr := Low(TTyRelativeSibling) to High(TTyRelativeSibling) do
      if rr in ARules then
      begin
        s := Sib(AI, rr);
        if (s >= 0) and not placed[s] then Exit(False);
      end;
    Result := True;
  end;

  { One axis of one node, VCL's order (see the declaration). AHoriz picks the rules and the
    box sides; APos / ALen come in as where the child is and leave as where it goes. }
  procedure LayOutAxis(AI: Integer; AHoriz: Boolean; var APos, ALen: Integer);
  var
    nd: TTyRelativeNode;
    s, t, pStart, pEnd, lo, hi: Integer;
    rStartPanel, rEndPanel, rCentrePanel: TTyRelativePanelAlign;
    rStartWith, rEndWith, rBefore, rAfter, rCentreWith: TTyRelativeSibling;

    function BoxStart(AN: Integer): Integer;
    begin
      if AHoriz then Result := bx[AN].Left else Result := bx[AN].Top;
    end;

    function BoxEnd(AN: Integer): Integer;
    begin
      if AHoriz then Result := bx[AN].Right else Result := bx[AN].Bottom;
    end;

    { Stretch between AStart and AEnd: held to the constraints; a KeepSize child, or one the
      stretch would leave 0 or narrower, keeps its own size at AStart. }
    procedure Stretch(AStart, AEnd: Integer);
    var l: Integer;
    begin
      APos := AStart;
      if nd.KeepSize then Exit;
      l := AEnd - AStart;
      if (hi > 0) and (l > hi) then l := hi;
      if (lo > 0) and (l < lo) then l := lo;
      if l >= 1 then ALen := l;
    end;

  begin
    nd := ANodes[AI];
    if AHoriz then
    begin
      pStart := APanel.Left; pEnd := APanel.Right;
      rStartPanel := rpaLeft; rEndPanel := rpaRight; rCentrePanel := rpaHorizontalCenter;
      rStartWith := rsAlignLeftWith; rEndWith := rsAlignRightWith;
      rBefore := rsLeftOf; rAfter := rsRightOf; rCentreWith := rsAlignHorizontalCenterWith;
      lo := nd.MinWidth; hi := nd.MaxWidth;
    end
    else
    begin
      pStart := APanel.Top; pEnd := APanel.Bottom;
      rStartPanel := rpaTop; rEndPanel := rpaBottom; rCentrePanel := rpaVerticalCenter;
      rStartWith := rsAlignTopWith; rEndWith := rsAlignBottomWith;
      rBefore := rsAbove; rAfter := rsBelow; rCentreWith := rsAlignVerticalCenterWith;
      lo := nd.MinHeight; hi := nd.MaxHeight;
    end;

    { 1. The panel. }
    if (rStartPanel in nd.PanelAlign) and (rEndPanel in nd.PanelAlign) then
      Stretch(pStart, pEnd)
    else if rStartPanel in nd.PanelAlign then
      APos := pStart
    else if rEndPanel in nd.PanelAlign then
      APos := pEnd - ALen;
    if rCentrePanel in nd.PanelAlign then
      APos := pStart + ((pEnd - pStart) - ALen) div 2;

    { 2. Sibling edges. }
    s := Sib(AI, rStartWith);
    t := Sib(AI, rEndWith);
    if s >= 0 then
    begin
      if t >= 0 then
        Stretch(BoxStart(s), BoxEnd(t))
      else if rEndPanel in nd.PanelAlign then
        Stretch(BoxStart(s), APos + ALen)
      else
        APos := BoxStart(s);
    end
    else if t >= 0 then
    begin
      if rStartPanel in nd.PanelAlign then
        Stretch(APos, BoxEnd(t))
      else
        APos := BoxEnd(t) - ALen;
    end;

    { 3. Position: before the sibling, else after it. Moves, never stretches. }
    s := Sib(AI, rBefore);
    if s >= 0 then
      APos := BoxStart(s) - ASpacing - ALen
    else
    begin
      s := Sib(AI, rAfter);
      if s >= 0 then APos := BoxEnd(s) + ASpacing;
    end;

    { 4. Centred on a sibling, last. }
    s := Sib(AI, rCentreWith);
    if s >= 0 then
      APos := BoxStart(s) + (BoxEnd(s) - BoxStart(s)) div 2 - ALen div 2;
  end;

  procedure LayOutH(AI: Integer);
  var pos, len: Integer;
  begin
    pos := ANodes[AI].Left;
    len := ANodes[AI].Width;
    LayOutAxis(AI, True, pos, len);
    bx[AI].Left := pos;
    bx[AI].Right := pos + len;
  end;

  procedure LayOutV(AI: Integer);
  var pos, len: Integer;
  begin
    pos := ANodes[AI].Top;
    len := ANodes[AI].Height;
    LayOutAxis(AI, False, pos, len);
    bx[AI].Top := pos;
    bx[AI].Bottom := pos + len;
  end;

  { Each axis on its own: a child placed right of A and centred down on B depends on A across
    and on B down, and B may well depend on it across without that being a circle. Dependency
    order by ready-sweeps; a sweep that places nothing leaves only circles (and the children
    hanging off them): the first unplaced child gives up its sibling rules ON THIS AXIS, and the
    sweeps go on. Each break places a child, so this ends. }
  procedure SolveAxis(AHoriz: Boolean);
  var
    rules: TTyRelativeSiblings;
    done, k: Integer;
    progressed: Boolean;
  begin
    if AHoriz then rules := HRules else rules := VRules;
    for k := 0 to n - 1 do
    begin
      placed[k] := False;
      broken[k] := False;
    end;
    done := 0;
    while done < n do
    begin
      progressed := False;
      for k := 0 to n - 1 do
        if (not placed[k]) and Ready(k, rules) then
        begin
          if AHoriz then LayOutH(k) else LayOutV(k);
          placed[k] := True;
          Inc(done);
          progressed := True;
        end;
      if not progressed then
        for k := 0 to n - 1 do
          if not placed[k] then
          begin
            broken[k] := True;
            if AHoriz then LayOutH(k) else LayOutV(k);
            placed[k] := True;
            Inc(done);
            Break;
          end;
    end;
  end;

begin
  Result := nil;
  bx := nil;
  n := Length(ANodes);
  SetLength(bx, n);
  if n = 0 then Exit(bx);
  SetLength(placed, n);
  SetLength(broken, n);
  for i := 0 to n - 1 do
    bx[i] := Rect(ANodes[i].Left, ANodes[i].Top,
      ANodes[i].Left + ANodes[i].Width, ANodes[i].Top + ANodes[i].Height);
  SolveAxis(True);
  SolveAxis(False);
  Result := bx;
end;

{ --- TTyRelativePanelControlItem ------------------------------------------------- }

function TTyRelativePanelControlItem.Panel: TTyCustomRelativePanel;
begin
  Result := nil;
  if (Collection <> nil) and (Collection.Owner is TTyCustomRelativePanel) then
    Result := TTyCustomRelativePanel(Collection.Owner);
end;

function TTyRelativePanelControlItem.GetDisplayName: string;
begin
  if FControl <> nil then
    Result := '[' + FControl.Name + ']'
  else
    Result := inherited GetDisplayName;
end;

procedure TTyRelativePanelControlItem.Assign(Source: TPersistent);
var
  src: TTyRelativePanelControlItem;
  r: TTyRelativeSibling;
begin
  if Source is TTyRelativePanelControlItem then
  begin
    src := TTyRelativePanelControlItem(Source);
    Control := src.Control;
    for r := Low(TTyRelativeSibling) to High(TTyRelativeSibling) do
      SetSibling(Ord(r), src.FSiblings[r]);
    FPanelAlign := src.FPanelAlign;
    FOrphans := src.FOrphans;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

function TTyRelativePanelControlItem.AllowAdd: Boolean;
begin
  Result := False;
end;

function TTyRelativePanelControlItem.AllowDelete: Boolean;
begin
  Result := False;
end;

function TTyRelativePanelControlItem.HasRules: Boolean;
var
  r: TTyRelativeSibling;
begin
  Result := (FPanelAlign <> []) or (FOrphans <> []);
  if Result then Exit;
  for r := Low(TTyRelativeSibling) to High(TTyRelativeSibling) do
    if FSiblings[r] <> nil then Exit(True);
end;

procedure TTyRelativePanelControlItem.ClearRules;
var
  r: TTyRelativeSibling;
begin
  for r := Low(TTyRelativeSibling) to High(TTyRelativeSibling) do
    FSiblings[r] := nil;
  FPanelAlign := [];
  FOrphans := [];
  Changed(False);
end;

function TTyRelativePanelControlItem.SiblingOf(ARule: TTyRelativeSibling): TControl;
begin
  Result := FSiblings[ARule];
end;

procedure TTyRelativePanelControlItem.SetControl(AValue: TControl);
var
  p: TTyCustomRelativePanel;
begin
  if FControl = AValue then Exit;
  FControl := AValue;
  p := Panel;
  if (FControl <> nil) and (p <> nil) then
    FControl.FreeNotification(p);
  Changed(False);
end;

function TTyRelativePanelControlItem.GetSibling(AIndex: Integer): TControl;
begin
  Result := FSiblings[TTyRelativeSibling(AIndex)];
end;

procedure TTyRelativePanelControlItem.SetSibling(AIndex: Integer; AValue: TControl);
var
  r: TTyRelativeSibling;
  p: TTyCustomRelativePanel;
begin
  r := TTyRelativeSibling(AIndex);
  Exclude(FOrphans, r);
  if FSiblings[r] = AValue then Exit;
  FSiblings[r] := AValue;
  p := Panel;
  if (AValue <> nil) and (p <> nil) then
    AValue.FreeNotification(p);
  Changed(False);
end;

function TTyRelativePanelControlItem.GetPanelAlign(AIndex: Integer): Boolean;
begin
  Result := TTyRelativePanelAlign(AIndex) in FPanelAlign;
end;

procedure TTyRelativePanelControlItem.SetPanelAlign(AIndex: Integer; AValue: Boolean);
var
  a: TTyRelativePanelAlign;
begin
  a := TTyRelativePanelAlign(AIndex);
  if (a in FPanelAlign) = AValue then Exit;
  if AValue then Include(FPanelAlign, a) else Exclude(FPanelAlign, a);
  Changed(False);
end;

{ --- TTyRelativePanelControlCollection ------------------------------------------- }

constructor TTyRelativePanelControlCollection.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TTyRelativePanelControlItem);
end;

function TTyRelativePanelControlCollection.GetItem(AIndex: Integer): TTyRelativePanelControlItem;
begin
  Result := TTyRelativePanelControlItem(inherited GetItem(AIndex));
end;

function TTyRelativePanelControlCollection.Add: TTyRelativePanelControlItem;
begin
  Result := TTyRelativePanelControlItem(inherited Add);
end;

function TTyRelativePanelControlCollection.IndexOf(AControl: TControl): Integer;
begin
  if AControl <> nil then
    for Result := 0 to Count - 1 do
      if Items[Result].Control = AControl then Exit;
  Result := -1;
end;

function TTyRelativePanelControlCollection.ItemOf(AControl: TControl): TTyRelativePanelControlItem;
var
  i: Integer;
begin
  i := IndexOf(AControl);
  if i >= 0 then Result := Items[i] else Result := nil;
end;

function TTyRelativePanelControlCollection.AllowAdd: Boolean;
begin
  Result := False;
end;

function TTyRelativePanelControlCollection.AllowDelete: Boolean;
begin
  Result := False;
end;

procedure TTyRelativePanelControlCollection.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  if Owner is TTyCustomRelativePanel then
    TTyCustomRelativePanel(Owner).PerformLayout;
end;

{ --- TTyCustomRelativePanel ------------------------------------------------------ }

constructor TTyCustomRelativePanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FControlCollection := TTyRelativePanelControlCollection.Create(Self);
  { The rules place the children, LCL's autosizing must not: an AutoSize panel otherwise moved
    its children to the top-left, the rules moved them back, and LCL raised "ChangeBounds loop
    detected". The panel shifts them itself, once, the way VCL's CanAutoSize does (DoAutoSize). }
  ControlStyle := ControlStyle + [csAutoSizeKeepChildLeft, csAutoSizeKeepChildTop];
  FSpacing := 8;               { fallback; unused while FSpacingExplicit=False }
  FSpacingExplicit := False;   { follow --spacing (density-aware) until pinned }
  Width := 240;
  Height := 160;
end;

destructor TTyCustomRelativePanel.Destroy;
begin
  inherited Destroy;
  FreeAndNil(FControlCollection);
end;

function TTyCustomRelativePanel.GetStyleTypeKey: string;
begin
  Result := 'TyPanel';   // reuse the TyPanel theme; NO new .tycss selector
end;

procedure TTyCustomRelativePanel.SetControlCollection(AValue: TTyRelativePanelControlCollection);
begin
  FControlCollection.Assign(AValue);
end;

function TTyCustomRelativePanel.ItemFor(AControl: TControl;
  ACreate: Boolean): TTyRelativePanelControlItem;
begin
  Result := nil;
  if (AControl = nil) or (FControlCollection = nil) then Exit;
  Result := FControlCollection.ItemOf(AControl);
  if (Result = nil) and ACreate then
  begin
    FControlCollection.BeginUpdate;   // no layout for a half-made item
    try
      Result := FControlCollection.Add;
      Result.Control := AControl;
    finally
      FControlCollection.EndUpdate;
    end;
  end;
end;

function TTyCustomRelativePanel.GetSpacing: Integer;
begin
  if FSpacingExplicit then
    Result := FSpacing
  else
    Result := ActiveController.Metric('--spacing', 8);
end;

procedure TTyCustomRelativePanel.SetSpacing(AValue: Integer);
var
  was: Integer;
begin
  if AValue < 0 then AValue := 0;
  { #146: compared with the spacing in use -- the theme's, until it is pinned -- not with the
    field, whose 8 under a theme of another --spacing made Spacing := 8 change nothing. }
  was := GetSpacing;
  FSpacingExplicit := True;   { even if the value equals the fallback, the host meant to pin it }
  FSpacing := AValue;
  if was = AValue then Exit;
  PerformLayout;
end;

function TTyCustomRelativePanel.ContentRect: TRect;
var
  S: TTyStyleSet;
  padL, padT, padR, padB, ppi: Integer;
begin
  // The interior after the theme's padding (same inset TTyPanel.RenderTo uses), scaled
  // to the control's DPI exactly like TTyPainter.Scale (MulDiv(logical, ppi, 96)).
  S := CurrentStyle;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  if tpPadding in S.Present then
  begin
    padL := MulDiv(S.Padding.Left, ppi, 96);
    padT := MulDiv(S.Padding.Top, ppi, 96);
    padR := MulDiv(S.Padding.Right, ppi, 96);
    padB := MulDiv(S.Padding.Bottom, ppi, 96);
  end
  else
  begin
    padL := 0; padT := 0; padR := 0; padB := 0;
  end;
  Result := Rect(padL, padT, Width - padR, Height - padB);
  InflateRect(Result, -BorderInsetPx, -BorderInsetPx);   // and the BorderWidth band (#115)
  // Never let padding invert the rect (tiny panel + big padding).
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

procedure TTyCustomRelativePanel.SetRules(AControl: TControl; ARules: TTyRelativeRules;
  AAnchor: TControl);
var
  it: TTyRelativePanelControlItem;
begin
  if AControl = nil then Exit;
  // An empty rule set = clear (a child with no rules keeps its own position).
  if ARules = [] then
  begin
    ClearRules(AControl);
    Exit;
  end;
  it := ItemFor(AControl, True);
  FControlCollection.BeginUpdate;   // one layout for the whole set
  try
    it.ClearRules;
    if AAnchor <> nil then
    begin
      if trRightOf in ARules then it.RightOf := AAnchor;
      if trLeftOf in ARules then it.LeftOf := AAnchor;
      if trBelow in ARules then it.Below := AAnchor;
      if trAbove in ARules then it.Above := AAnchor;
      if traAlignLeftOf in ARules then it.AlignLeftWith := AAnchor;
      if traAlignRightOf in ARules then it.AlignRightWith := AAnchor;
      if traAlignTopOf in ARules then it.AlignTopWith := AAnchor;
      if traAlignBottomOf in ARules then it.AlignBottomWith := AAnchor;
    end
    else
    begin
      { A sibling rule given no sibling is kept, as the code API always kept it: GetRules and
        RuledChildCount report it, and the layout has nothing to place the child against. }
      if trRightOf in ARules then Include(it.FOrphans, rsRightOf);
      if trLeftOf in ARules then Include(it.FOrphans, rsLeftOf);
      if trBelow in ARules then Include(it.FOrphans, rsBelow);
      if trAbove in ARules then Include(it.FOrphans, rsAbove);
      if traAlignLeftOf in ARules then Include(it.FOrphans, rsAlignLeftWith);
      if traAlignRightOf in ARules then Include(it.FOrphans, rsAlignRightWith);
      if traAlignTopOf in ARules then Include(it.FOrphans, rsAlignTopWith);
      if traAlignBottomOf in ARules then Include(it.FOrphans, rsAlignBottomWith);
    end;
    it.AlignLeftWithPanel := traAlignParentLeft in ARules;
    it.AlignRightWithPanel := traAlignParentRight in ARules;
    it.AlignTopWithPanel := traAlignParentTop in ARules;
    it.AlignBottomWithPanel := traAlignParentBottom in ARules;
    it.AlignHorizontalCenterWithPanel :=
      ARules * [traCenterHorizontal, traCenterInParent] <> [];
    it.AlignVerticalCenterWithPanel :=
      ARules * [traCenterVertical, traCenterInParent] <> [];
  finally
    FControlCollection.EndUpdate;   // Update -> PerformLayout
  end;
end;

function TTyCustomRelativePanel.GetRules(AControl: TControl): TTyRelativeRules;
var
  it: TTyRelativePanelControlItem;

  function Has(ARule: TTyRelativeSibling): Boolean;
  begin
    Result := (it.SiblingOf(ARule) <> nil) or (ARule in it.FOrphans);
  end;

begin
  Result := [];
  it := ItemFor(AControl, False);
  if it = nil then Exit;
  if Has(rsRightOf) then Include(Result, trRightOf);
  if Has(rsLeftOf) then Include(Result, trLeftOf);
  if Has(rsBelow) then Include(Result, trBelow);
  if Has(rsAbove) then Include(Result, trAbove);
  if Has(rsAlignLeftWith) then Include(Result, traAlignLeftOf);
  if Has(rsAlignRightWith) then Include(Result, traAlignRightOf);
  if Has(rsAlignTopWith) then Include(Result, traAlignTopOf);
  if Has(rsAlignBottomWith) then Include(Result, traAlignBottomOf);
  if it.AlignLeftWithPanel then Include(Result, traAlignParentLeft);
  if it.AlignRightWithPanel then Include(Result, traAlignParentRight);
  if it.AlignTopWithPanel then Include(Result, traAlignParentTop);
  if it.AlignBottomWithPanel then Include(Result, traAlignParentBottom);
  if it.AlignHorizontalCenterWithPanel and it.AlignVerticalCenterWithPanel then
    Include(Result, traCenterInParent)
  else if it.AlignHorizontalCenterWithPanel then
    Include(Result, traCenterHorizontal)
  else if it.AlignVerticalCenterWithPanel then
    Include(Result, traCenterVertical);
end;

function TTyCustomRelativePanel.GetAnchor(AControl: TControl): TControl;
const
  Order: array[0..9] of TTyRelativeSibling = (rsRightOf, rsLeftOf, rsBelow, rsAbove,
    rsAlignLeftWith, rsAlignRightWith, rsAlignTopWith, rsAlignBottomWith,
    rsAlignHorizontalCenterWith, rsAlignVerticalCenterWith);
var
  it: TTyRelativePanelControlItem;
  i: Integer;
begin
  Result := nil;
  it := ItemFor(AControl, False);
  if it = nil then Exit;
  for i := 0 to High(Order) do
    if it.SiblingOf(Order[i]) <> nil then Exit(it.SiblingOf(Order[i]));
end;

procedure TTyCustomRelativePanel.ClearRules(AControl: TControl);
var
  it: TTyRelativePanelControlItem;
begin
  it := ItemFor(AControl, False);
  if (it <> nil) and it.HasRules then
    it.ClearRules;   // Changed -> PerformLayout
end;

function TTyCustomRelativePanel.RuledChildCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  if FControlCollection = nil then Exit;
  for i := 0 to FControlCollection.Count - 1 do
    if FControlCollection[i].HasRules then Inc(Result);
end;

function TTyCustomRelativePanel.GetControlIndex(AControl: TControl): Integer;
begin
  Result := FControlCollection.IndexOf(AControl);
end;

procedure TTyCustomRelativePanel.SetControlIndex(AControl: TControl; AIndex: Integer);
var
  cur: Integer;
begin
  cur := GetControlIndex(AControl);
  if (cur < 0) or (AIndex < 0) or (AIndex >= FControlCollection.Count) or (cur = AIndex) then Exit;
  FControlCollection[cur].Index := AIndex;
  PerformLayout;
end;

procedure TTyCustomRelativePanel.PerformLayout;
var
  nodes: TTyRelativeNodes;
  boxes: TTyRelativeBoxes;
  items: array of TTyRelativePanelControlItem;
  i, m, k: Integer;
  it: TTyRelativePanelControlItem;
  ctl, sib: TControl;
  r: TTyRelativeSibling;
  b: TRect;
begin
  if FInLayout or FInAutoSize or (FControlCollection = nil) then Exit;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if FControlCollection.UpdateCount > 0 then Exit;

  { #174: only the children that are ours now. A control with rules that moved to another parent
    is left alone there; its rules stay, and apply again if it comes back. A rule naming it has
    no sibling meanwhile. }
  SetLength(items, FControlCollection.Count);
  m := 0;
  for i := 0 to FControlCollection.Count - 1 do
  begin
    it := FControlCollection[i];
    if (it.Control <> nil) and (it.Control.Parent = Self) then
    begin
      items[m] := it;
      Inc(m);
    end;
  end;
  if m = 0 then Exit;

  SetLength(nodes, m);
  for i := 0 to m - 1 do
  begin
    ctl := items[i].Control;
    nodes[i].Left := ctl.Left;
    nodes[i].Top := ctl.Top;
    nodes[i].Width := ctl.Width;
    nodes[i].Height := ctl.Height;
    { A child that sizes itself is not stretched: LCL's autosizing would size it back after every
      layout, and the two would take turns for ever. }
    nodes[i].KeepSize := ctl.AutoSize;
    { What a stretch will really give: siblings are placed against the child's real box. }
    nodes[i].MinWidth := ctl.Constraints.MinWidth;
    nodes[i].MaxWidth := ctl.Constraints.MaxWidth;
    nodes[i].MinHeight := ctl.Constraints.MinHeight;
    nodes[i].MaxHeight := ctl.Constraints.MaxHeight;
    nodes[i].PanelAlign := items[i].FPanelAlign;
    for r := Low(TTyRelativeSibling) to High(TTyRelativeSibling) do
    begin
      nodes[i].Siblings[r] := -1;
      sib := items[i].SiblingOf(r);
      if sib = nil then Continue;
      for k := 0 to m - 1 do
        if items[k].Control = sib then
        begin
          nodes[i].Siblings[r] := k;
          Break;
        end;
    end;
  end;

  { Spacing is logical px (it follows the theme's --spacing until pinned); the children's
    sizes and the content rect it is solved with are device px. ContentRect scales its
    padding the same way. }
  boxes := TyRelativeLayout(nodes, ContentRect, MulDiv(GetSpacing, Font.PixelsPerInch, 96));

  FInLayout := True;
  DisableAlign;
  try
    for i := 0 to m - 1 do
    begin
      if not items[i].HasRules then Continue;   // a child with no rules stays as it is put
      b := boxes[i];
      items[i].Control.SetBounds(b.Left, b.Top, b.Right - b.Left, b.Bottom - b.Top);
    end;
  finally
    EnableAlign;
    FInLayout := False;
  end;
end;

procedure TTyCustomRelativePanel.AlignControls(AControl: TControl; var RemainingClientRect: TRect);
begin
  { Not inherited, as VCL's TRelativePanel: the rules place the children, and a child's Align,
    Anchors or the panel's ChildSizing would fight them. }
  PerformLayout;
end;

procedure TTyCustomRelativePanel.DoAutoSize;
var
  ext, cr: TRect;
  i, dx, dy: Integer;
  c: TControl;
  any: Boolean;
begin
  FInAutoSize := True;
  try
    { VCL's CanAutoSize: the children move together so that their extent starts at the
      content's top-left, then the panel takes the extent's size (CalculatePreferredSize). LCL's
      own shifting is off (csAutoSizeKeepChild*); done here, it happens once and the rules are
      laid out after it, not against it. }
    any := False;
    ext := Rect(0, 0, 0, 0);
    for i := 0 to ControlCount - 1 do
    begin
      c := Controls[i];
      if not c.Visible and not (csDesigning in ComponentState) then Continue;
      if not any then ext := c.BoundsRect else UnionRect(ext, ext, c.BoundsRect);
      any := True;
    end;
    if any then
    begin
      cr := ContentRect;
      dx := 0;
      dy := 0;
      { Only shift a free axis that can shrink to the children's extent. A docked panel
        or one held open by its constraints still needs the rules' original offsets. }
      if not WidthIsAnchored and
        (Constraints.MinMaxWidth(Width + ext.Width - cr.Width) = Width + ext.Width - cr.Width) then
        dx := ext.Left - cr.Left;
      if not HeightIsAnchored and
        (Constraints.MinMaxHeight(Height + ext.Height - cr.Height) = Height + ext.Height - cr.Height) then
        dy := ext.Top - cr.Top;
      if (dx <> 0) or (dy <> 0) then
        for i := 0 to ControlCount - 1 do
        begin
          c := Controls[i];
          if not c.Visible and not (csDesigning in ComponentState) then Continue;
          c.SetBounds(c.Left - dx, c.Top - dy, c.Width, c.Height);
        end;
    end;
    inherited DoAutoSize;
  finally
    FInAutoSize := False;
  end;
  PerformLayout;
end;

procedure TTyCustomRelativePanel.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  ext, cr: TRect;
  i: Integer;
  c: TControl;
  any: Boolean;
begin
  { VCL's: the extent of the children plus the frame (padding and BorderWidth). }
  any := False;
  ext := Rect(0, 0, 0, 0);
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if not c.Visible and not (csDesigning in ComponentState) then Continue;
    if not any then ext := c.BoundsRect else UnionRect(ext, ext, c.BoundsRect);
    any := True;
  end;
  if not any then
  begin
    inherited CalculatePreferredSize(PreferredWidth, PreferredHeight, WithThemeSpace);
    Exit;
  end;
  cr := ContentRect;
  PreferredWidth := (ext.Right - ext.Left) + (Width - (cr.Right - cr.Left));
  PreferredHeight := (ext.Bottom - ext.Top) + (Height - (cr.Bottom - cr.Top));
end;

procedure TTyCustomRelativePanel.AdjustSize;
begin
  inherited AdjustSize;
  PerformLayout;   // guarded: not while loading, destroying or already laying out
end;

procedure TTyCustomRelativePanel.Resize;
begin
  inherited Resize;
  PerformLayout;
end;

procedure TTyCustomRelativePanel.Loaded;
var
  i: Integer;
  it: TTyRelativePanelControlItem;
begin
  inherited Loaded;
  if FControlCollection = nil then Exit;
  FControlCollection.BeginUpdate;
  try
    { An item whose control the form file did not resolve is of no use. }
    for i := FControlCollection.Count - 1 downto 0 do
      if FControlCollection[i].Control = nil then
        FControlCollection.Delete(i);
    { A child the form file gave no item -- one written before #473, or by hand -- gets one. }
    for i := 0 to ControlCount - 1 do
      if FControlCollection.IndexOf(Controls[i]) < 0 then
      begin
        it := FControlCollection.Add;
        it.Control := Controls[i];
      end;
  finally
    FControlCollection.EndUpdate;   // lays out
  end;
end;

procedure TTyCustomRelativePanel.CMControlChange(var Message: TCMControlChange);
begin
  inherited;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if Message.Inserting and (Message.Control <> nil) and (Message.Control.Parent = Self) then
  begin
    { As VCL's TRelativePanel (and LCL's TFlowPanel): the panel places the child, so it gets no
      anchors -- with the default [akLeft, akTop] LCL's autosizing would move it. }
    Message.Control.Anchors := [];
    { A control coming back (#174) has its item, and its rules apply again at once. }
    if ItemFor(Message.Control, True).HasRules then
      PerformLayout;
  end;
  { Taken off: the item stays (#174), the layout has one child fewer -- LCL realigns. }
end;

procedure TTyCustomRelativePanel.Notification(AComponent: TComponent; Operation: TOperation);
var
  i: Integer;
  it: TTyRelativePanelControlItem;
  r: TTyRelativeSibling;
  didChange: Boolean;
begin
  inherited Notification(AComponent, Operation);
  if (Operation <> opRemove) or not (AComponent is TControl) then Exit;
  if FControlCollection = nil then Exit;
  didChange := False;
  FControlCollection.BeginUpdate;
  try
    for i := FControlCollection.Count - 1 downto 0 do
    begin
      it := FControlCollection[i];
      // The removed control's own item goes.
      if it.Control = AComponent then
      begin
        it.FControl := nil;
        FControlCollection.Delete(i);
        didChange := True;
        Continue;
      end;
      // A rule naming it loses its sibling; the code API still reports it (FOrphans), and
      // the rule does nothing.
      for r := Low(TTyRelativeSibling) to High(TTyRelativeSibling) do
        if it.FSiblings[r] = AComponent then
        begin
          it.FSiblings[r] := nil;
          Include(it.FOrphans, r);
          didChange := True;
        end;
    end;
  finally
    if didChange and not (csDestroying in ComponentState) then
      FControlCollection.EndUpdate    // lays out
    else
    begin
      { No change, or the panel is going: close the update without a layout. }
      FInLayout := True;
      try
        FControlCollection.EndUpdate;
      finally
        FInLayout := False;
      end;
    end;
  end;
end;

end.
