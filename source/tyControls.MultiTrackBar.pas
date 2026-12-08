unit tyControls.MultiTrackBar;
{$mode objfpc}{$H+}

{ Track bars with more than one thumb (#36): the ordered thumb model shared by TTyRangeTrackBar
  (one or more ranges) and TTyMultiTrackBar (several values).

  TTyMultiTrackBarBase sits BESIDE TTyCustomTrackBar rather than under it: that class is built
  around a single Position. What the two share is the geometry (TyTrackThumbOffset /
  TyTrackPosFromOffset, TyTrackThumbLen, TyTrackSlideRect, TyTrackGrooveRect) and the tick band
  (TyLayoutTrackTicks / TyDrawTrackTicks), all unit-level in tyControls.TrackBar -- so a
  multi-thumb bar with one thumb at V draws exactly what a TTyTrackBar at Position V draws.

  The classes. TTyMultiTrackBarBase is the shared intermediate (as TTyGlyphButtonBase is for the
  glyph buttons): the model, the picture and the interaction, nothing published. Each final
  class has its custom class on it -- TTyCustomRangeTrackBar / TTyRangeTrackBar and
  TTyCustomMultiTrackBar / TTyMultiTrackBar -- which maps a collection onto the thumbs.
  TTyCustomGradientTrackBar / TTyGradientTrackBar builds on the multi-value one: its thumbs
  are a gradient's colour stops. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LCLIntf, LMessages, Forms,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.TrackBar;

const
  { The theme keys of the parts a multi-thumb bar draws on top of TTyTrackBar's groove and
    thumb. A range's span is LCL's selection range, so it is #37's key; a styled stretch
    between two thumbs of TTyMultiTrackBar is resolved as TyTrackSegment.<its StyleClass>. }
  TyTrackSelectionKey = 'TyTrackSelection';
  TyTrackSegmentKey = 'TyTrackSegment';
  { A thumb dragged off the track far enough to be removed on release is resolved with this
    class added to its own: TyTrackThumb.removing (an opacity there fades it). }
  TyTrackRemovingClass = 'removing';
  { TTyGradientTrackBar adds this class to every stop's own: TyTrackThumb.stop. A stop is filled
    with its own colour, so the theme gives it an edge that keeps a white stop on a light
    surface (or a black one on a dark surface) in sight. }
  TyTrackStopClass = 'stop';
  { How far off the track (logical px, from the control's edge across the track) a thumb has
    to be dragged before a release removes it; a theme sets it as a metric. }
  TyTrackRemoveDistanceVar = '--track-remove-distance';
  TyTrackRemoveDistance = 24;

type
  { A thumb moved, or was selected; AIndex is its place in ThumbValues (-1 = none selected). }
  TTyTrackThumbEvent = procedure(Sender: TObject; AIndex: Integer) of object;
  { The user is about to move thumb AIndex to AValue -- a drag step, a key, a wheel notch, or the
    nearest thumb jumping to a press on the bare track. Asked BEFORE the value changes, and only
    when it would: AValue is where the thumb would go, already held between its neighbours
    (each +/- MinGap) and Min..Max. AAllow := False and the thumb stays where it is (no
    OnThumbChange, no OnChange); change AValue and the thumb goes there instead, held between
    the neighbours and Min..Max again. Moves made from code are not asked. }
  TTyTrackThumbChangingEvent = procedure(Sender: TObject; AIndex: Integer; var AValue: Integer;
    var AAllow: Boolean) of object;
  { Owner-draw: the track (the groove with the range highlight or segment fills on it), asked
    before it is painted. ARect is the groove in APainter's coordinates; set ADefaultDraw to
    False and the bar paints none of the track -- what the handler drew is the track. }
  TTyTrackDrawEvent = procedure(Sender: TObject; APainter: TTyPainter; const ARect: TRect;
    var ADefaultDraw: Boolean) of object;
  { Owner-draw of a thumb is TTyTrackDrawThumbEvent, in tyControls.TrackBar: TTyTrackBar has
    the same event (#242). A thumb dragged off the track far enough to be removed on
    release comes with the removing look in its style; the bar's RemovingThumb names it. }
  { Owner-draw: segment AIndex (0..ThumbCount), asked before its default fill -- for every
    segment, filled by default or not. ARect is that stretch of groove, thumb centre to thumb
    centre (SegmentSpan along the track, the groove's thickness across it); it may be empty
    where two thumbs sit on one value. ADefaultDraw := False skips that segment's default fill
    only. }
  TTyTrackDrawSegmentEvent = procedure(Sender: TObject; APainter: TTyPainter; AIndex: Integer;
    const ARect: TRect; var ADefaultDraw: Boolean) of object;
  { A left press on the track where there is no thumb, AValue the value under the pointer
    (ValueAtPoint). Asked BEFORE the bar brings the nearest thumb there; AHandled := True and
    the bar does nothing more with the press -- no thumb moves, the selection stays. The
    handler may add or remove ranges / thumbs: the bar looks again at what is under the
    pointer afterwards. }
  TTyTrackClickEvent = procedure(Sender: TObject; AValue: Integer;
    var AHandled: Boolean) of object;
  { The user is about to remove thumb AIndex (dragged off the track and released, or Delete):
    AAllow := False keeps it. Asked only when the thumb would go -- AllowUserThumbs on and more
    thumbs than MinThumbs. Removals made from code are not asked. }
  TTyTrackThumbRemovingEvent = procedure(Sender: TObject; AIndex: Integer;
    var AAllow: Boolean) of object;

  { THE MODEL. The thumbs are an ordered array of integers, FValues, that always holds:

      ascending, FValues[i+1] - FValues[i] >= MinGap, every value within Min..Max.

    SetThumbValue is the one way a single thumb moves from code: it clamps the value between its
    neighbours (each +/- MinGap) and Min..Max, and fires OnThumbChange(Self, AIndex) and
    OnChange only when the value actually changed. The mouse, the keyboard and the wheel go
    through UserMoveThumb, which clamps the same way and asks OnThumbChanging first: the
    application can refuse the move or put the thumb elsewhere (pin a thumb, snap to a step)
    without taking the thumb out of the interaction, as Enabled = False would. As in the LCL,
    the event intercepts the user, not the program -- a value set from code is not asked.

    Normalize puts an arbitrary array back into that shape -- sorted, then pushed apart left to
    right and, where that runs past Max, back from the right. It runs when Min, Max or MinGap
    change and when a form has been read (Loaded); while a form is being read nothing is
    clamped and no event fires, so the order the .lfm lists the values in does not matter.

    A MinGap the range cannot hold -- (ThumbCount - 1) * MinGap > Max - Min -- does not raise and
    is not rewritten: the thumbs are placed with (Max - Min) div (ThumbCount - 1) between them
    instead, and MinGap keeps the value it was given, so widening the range later brings the
    full gap back.

    THE PICTURE. Back to front: the groove (TyTrackGroove), the segments -- the stretches of
    groove between two thumbs that SegmentStyle names a theme key for -- then the thumbs
    (TyTrackThumb, each with its own hover / active state, StyleClass and Color), then the
    ticks and their labels. Segment I runs from the centre of thumb I - 1 to the centre of thumb
    I; segment 0 starts at the Min end of the groove and segment ThumbCount ends at its Max end.
    With ShowValue the readout comes last, in a strip the track gives up at the right end (the
    bottom when vertical), as on TTyTrackBar. OnDrawTrack is asked before the groove and its fills,
    OnDrawSegment before each segment's fill (every segment, filled by default or not; not at
    all when OnDrawTrack took the track over), OnDrawThumb before each thumb; each can take its
    part over (ADefaultDraw := False).

    What each thumb and segment looks like, and whether a thumb takes part in the interaction,
    is the final class's data (its collection items): the protected virtual Thumb* and
    SegmentStyle functions below are where it hands that over. Here every thumb is enabled,
    follows the theme and has no hint, and no segment is drawn.

    THE INTERACTION (only enabled thumbs take part). A left press on a thumb selects it and
    drags it from where it was grabbed; a press on the groove brings the nearest thumb there
    (the lower value on a tie) and drags it on -- unless OnTrackClick, asked first, handles the
    press. A drag step, a key, a wheel notch and that jump go through UserMoveThumb, so each
    stops MinGap short of a neighbour and is offered to OnThumbChanging first. The keyboard drives the selected thumb (none selected: the
    first enabled one), Tab / Shift+Tab step through the thumbs before leaving the control, and
    the hint over a thumb is that thumb's. Coming in from the keyboard starts at the near end:
    the first enabled thumb when entered forwards, the last when entered with Shift+Tab, so
    every thumb is one Tab away; entered by a click, the press picks the thumb. The wheel steps
    the thumb the keyboard drives by LineSize, up increasing, as TTyTrackBar's; on a Reversed
    bar the keys and the wheel move the thumb the same way on screen (TyTrackInputStep).

    No right-to-left mirroring, as TTyTrackBar: the value axis runs by Orientation and Reversed
    only.

    THE SWITCHES (protected, off; the final classes publish theirs) change what a user move
    does, never what the program does: AllowCrossing lets a thumb pass its neighbours,
    Pushable lets it push them along, AllowUserThumbs lets the user add and remove thumbs
    (ranges, on the range bar), DraggableRanges lets a press on a range's span drag it whole.
    The built-in behaviour comes after the application's events and stops where they say:
    a move (every pushed thumb, both ends of a dragged span too) goes through
    OnThumbChanging, an add or a span drag only happens for a press OnTrackClick did not
    handle, a removal goes through OnThumbRemoving. }
  TTyMultiTrackBarBase = class(TTyCustomControl)
  private
    FValues: array of Integer;
    FDeferChange: Integer;     // > 0 while a descendant rebuilds the thumbs from its items
    FChangePending: Boolean;   // ... and the values changed meanwhile: OnChange is owed
    FMin, FMax, FMinGap: Integer;
    FSelectedThumb: Integer;
    FOrientation: TTyTrackOrientation;
    FReversed: Boolean;
    FTickMarks: TTyTrackTickMark;
    FTickStyle: TTyTrackTickStyle;
    FManualTicks: array of Integer;
    FFrequency: Integer;
    FTickLabels: Boolean;
    FLineSize, FPageSize: Integer;
    { Where on the dragged thumb it was pressed, main-axis px from its centre. }
    FGrab: Integer;
    { The label strip's thickness on one tick side, measured at paint time and cached for
      CalculatePreferredSize (as TTyTrackBar does). }
    FTickLabelPx: Integer;
    FShowValue: Boolean;
    { The readout strip (right end / bottom) and the readout text's height, measured at paint
      time and cached, as TTyTrackBar's FValueAreaPx / FValueTextPx: the geometry (MainLen)
      and CalculatePreferredSize read them. 0 before the first paint. }
    FValueAreaPx: Integer;
    FValueTextPx: Integer;
    FOnFormatTickLabel: TTyTrackTickLabelEvent;
    FOnThumbChange: TTyTrackThumbEvent;
    FOnThumbChanging: TTyTrackThumbChangingEvent;
    FOnThumbSelect: TTyTrackThumbEvent;
    FOnChange: TNotifyEvent;
    FOnDrawTrack: TTyTrackDrawEvent;
    FOnDrawThumb: TTyTrackDrawThumbEvent;
    FOnDrawSegment: TTyTrackDrawSegmentEvent;
    FOnTrackClick: TTyTrackClickEvent;
    { The last first press (no ssDouble / ssTriple / ssQuad) landed on the track and
      OnTrackClick handled it: the further presses of that multi-click are part of the same
      click and do nothing. }
    FTrackClickTaken: Boolean;
    FAllowCrossing: Boolean;
    FPushable: Boolean;
    FAllowUserThumbs: Boolean;
    FMinThumbs, FMaxThumbs: Integer;
    FOnThumbRemoving: TTyTrackThumbRemovingEvent;
    { The thumb being dragged is off the track far enough to go on release (drawn removing). }
    FRemoving: Boolean;
    FDraggableRanges: Boolean;
    { The span being dragged whole (DraggableRanges): the index of its lower thumb, -1 = none.
      FGrab then holds where on the span it was pressed, from the lower thumb's centre. }
    FDragSpan: Integer;
    { #182: the mouse capture went elsewhere mid-drag; the next move ends the drag. }
    FCaptureLost: Boolean;
    { #182: ThumbKey of every thumb as the thumbs were last rebuilt or moved, and what the drag,
      the span drag and the hover were on when a rebuild began (-1 = nothing). }
    FThumbKeys: array of Integer;
    FHeldDrag, FHeldSpan, FHeldHover: Integer;
    { #182: OnChange fired so far, and how many had fired when the left button went down (-1 =
      no press): a press that changed something ends with EditingDone. }
    FChangeCount: Integer;
    FPressChanges: Integer;
    FPositionToolTip: TTyTrackPositionToolTip;
    FPositionToolTipFormat: string;
    FOnFormatPositionToolTip: TTyTrackFormatValueEvent;
    FTipWnd: THintWindow;   // #425: lazy; the value tip while a thumb is dragged
    { The press is over: EditingDone if it changed anything. }
    procedure EndPress;
    { The body of MouseDown / MouseMove; the overrides add the value tip after it (#425). }
    procedure PressAt(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DragAt(Shift: TShiftState; X, Y: Integer);
    { End a drag whose button-up went elsewhere: nothing moves, nothing is removed. }
    procedure EndLostDrag;
    procedure SetAllowCrossing(const AValue: Boolean);
    { The user moves AllowCrossing and Pushable make; see UserMoveThumb. }
    procedure UserCrossThumb(AIndex, AValue: Integer);
    procedure UserPushThumb(AIndex, AValue: Integer);
    { How far thumb AIndex can go up (AUp) or down with every thumb ahead of it pushed: to
      Max / Min less MinGap for each, or MinGap short of the first disabled thumb that way
      (a disabled thumb is not pushed). }
    function PushRoom(AIndex: Integer; AUp: Boolean): Integer;
    function ClampPushed(AIndex, AValue: Integer): Integer;
    procedure SetMinThumbs(const AValue: Integer);
    procedure SetMaxThumbs(const AValue: Integer);
    { The user removes thumb AIndex: offered to OnThumbRemoving when CanRemoveThumb. }
    function UserRemoveThumb(AIndex: Integer): Boolean;
    { AllowUserThumbs, and more thumbs than MinThumbs. }
    function CanRemoveThumb: Boolean;
    { Client point (X, Y) is off the track by more than RemoveDistance across it (Y on a
      horizontal bar, X on a vertical one), and a thumb dragged there would be removed. }
    function DraggedOff(X, Y: Integer): Boolean;
    { A press at client (X, Y), main-axis APos, on a span DraggableRanges drags (both ends
      enabled): the drag starts, the span's lower end is selected, True. }
    function StartSpanDrag(X, Y, APos: Integer): Boolean;
    function GetRemovingThumb: Integer;
    function GetThumbCount: Integer;
    function GetThumbValue(AIndex: Integer): Integer;
    procedure SetMin(const AValue: Integer);
    procedure SetMax(const AValue: Integer);
    procedure SetMinGap(const AValue: Integer);
    procedure SetSelectedThumb(AValue: Integer);
    procedure SetOrientation(const AValue: TTyTrackOrientation);
    procedure SetReversed(const AValue: Boolean);
    procedure SetTickMarks(const AValue: TTyTrackTickMark);
    procedure SetTickStyle(const AValue: TTyTrackTickStyle);
    procedure SetFrequency(const AValue: Integer);
    procedure SetTickLabels(const AValue: Boolean);
    procedure SetOnFormatTickLabel(const AValue: TTyTrackTickLabelEvent);
    procedure SetLineSize(const AValue: Integer);
    procedure SetPageSize(const AValue: Integer);
    procedure SetShowValue(const AValue: Boolean);
    procedure SetOnDrawTrack(const AValue: TTyTrackDrawEvent);
    procedure SetOnDrawThumb(const AValue: TTyTrackDrawThumbEvent);
    procedure SetOnDrawSegment(const AValue: TTyTrackDrawSegmentEvent);
    procedure CheckIndex(AIndex: Integer);
    { AValue held between thumb AIndex's neighbours (each +/- the effective gap) and Min..Max. }
    function ClampThumbValue(AIndex, AValue: Integer): Integer;
    { Thumb AIndex to AValue as given (already clamped): stored and reported when it differs. }
    procedure ApplyThumbValue(AIndex, AValue: Integer);
  protected
    { The thumb under a press (drawn active) and under the pointer (drawn hover); -1 = none. }
    FDragThumb: Integer;
    FHoverThumb: Integer;
    function GetStyleTypeKey: string; override;
    { The gap the thumbs are actually placed with: MinGap, or the most the range can hold. }
    function EffectiveGap: Integer;
    { Bring FValues back to the invariant. AFire: report each thumb that moved
      (OnThumbChange) and then OnChange once; False while settling a freshly read form. }
    procedure Normalize(AFire: Boolean);
    { Replace the whole set of thumbs (the final classes' collections). Stored as given while the
      form is being read; otherwise normalized at once, and OnChange fires if the result differs
      from what was there. }
    procedure SetThumbValues(const AValues: array of Integer);
    { Called whenever the values may have changed -- a thumb moved, Normalize ran (a set was
      replaced, a form was read, Min / Max / MinGap changed) -- after FValues holds the new
      values and before any event fires: a final class copies them back into its collection
      items here, so the items always read what the thumbs show, from the event handlers too. }
    procedure ValuesChanged; virtual;
    { #182: SetThumbValue asks this first. True: the final class has kept AValue as given for
      thumb AIndex -- its collection is between BeginUpdate and EndUpdate, which sorts the
      values out -- and the thumbs do not move now. Here False. }
    function HoldThumbValue(AIndex, AValue: Integer): Boolean; virtual;
    { A move the user makes -- drag, key, wheel, the jump to a press on the track: clamped as
      SetThumbValue clamps, then, when the thumb would really move, offered to
      OnThumbChanging, whose answer is clamped again and applied. An index outside the thumbs
      (the handler may have removed some) does nothing. }
    procedure UserMoveThumb(AIndex, AValue: Integer);
    procedure DoThumbChanging(AIndex: Integer; var AValue: Integer; var AAllow: Boolean); virtual;
    { A user move under AllowCrossing took thumb AFrom past its neighbours to index ATo: FValues
      is already in the new order (the other thumbs between the two indexes shifted by one
      towards AFrom). A final class moves its item the same way here, so the thumb's colour,
      hint and selection go with it; ValuesChanged follows. }
    procedure ThumbIndexMoved(AFrom, ATo: Integer); virtual;
    { #182: where a user move under AllowCrossing may take thumb AIndex, AValue held there. Here
      Min..Max: the thumb passes any other. The range bar keeps an end between the
      neighbouring ranges. }
    function ClampCrossing(AIndex, AValue: Integer): Integer; virtual;
    { Add a thumb at AValue (already where it may go) and return its index. Here: inserted
      into the thumbs as they are; a final class adds an item instead (TTyMultiTrackBar: one
      that follows the theme). The selection is the caller's to set. }
    function AddUserThumb(AValue: Integer): Integer; virtual;
    { The user adds at AValue (a press on the bare track, AllowUserThumbs on). Here: a thumb,
      held into the free stretch the value is in, MinGap from both neighbours, through
      AddUserThumb -- unless MaxThumbs is reached or the stretch has no room. The index of
      the thumb the press selects, -1 = nothing added (the press then does nothing). }
    function UserAddThumb(AValue: Integer): Integer; virtual;
    { True: the press that added a thumb drags it on (here). False: it only selects it -- unless
      the press is on a span that DraggableRanges drags, which then goes with the pointer. }
    function DragsAnAddedThumb: Boolean; virtual;
    { The span under client point (X, Y) that a press drags whole: the index of its lower
      thumb, -1 = none. Here there are no spans; the range bar names its ranges' highlights. }
    function SpanAtPoint(X, Y: Integer): Integer; virtual;
    { The user moves the span whose lower thumb is ALow (and the upper one ALow + 1) by
      ADelta: held at the neighbours (each +/- the effective gap) and Min..Max so its width
      never changes; then both ends are asked through OnThumbChanging, the lower first, each
      with where the step puts it. Either refusing stops the step; an end answering another
      value moves the span by that end's answer instead (the later answer wins), held again.
      Then each end's OnThumbChange (lower first) and one OnChange. }
    procedure UserMoveSpan(ALow, ADelta: Integer);
    { Thumb AIndex is drawn removing: here only the thumb RemovingThumb names; the range bar
      fades both ends of that thumb's range. }
    function DrawnRemoving(AIndex: Integer): Boolean; virtual;
    { Segment AIndex fades with the removing look (the opacity TyTrackThumb.removing
      resolves to): here none; the range bar fades the span of the range being removed. }
    function SegmentDrawnRemoving(AIndex: Integer): Boolean; virtual;
    { Remove thumb AIndex. Here: taken out of the thumbs, the selection dropped with it (or
      kept on its thumb, at its new index); a final class deletes its item instead. }
    procedure RemoveThumb(AIndex: Integer); virtual;
    procedure DoThumbRemoving(AIndex: Integer; var AAllow: Boolean); virtual;
    { The theme's --track-remove-distance (the bar's StyleOverride first) in device px at the
      bar's PPI. }
    function RemoveDistance: Integer;
    procedure DoThumbChange(AIndex: Integer); virtual;
    procedure DoThumbSelect(AIndex: Integer); virtual;
    procedure DoChange; virtual;
    { #182: what thumb AIndex is in the final class's items, the same number for the same thumb
      however the items are added, deleted or sorted: here -1 (no items). }
    function ThumbKey(AIndex: Integer): Integer; virtual;
    { #182: around a rebuild of the thumbs from the items, the drag, the span drag and the hover
      stay on the thumbs they were on (found again by ThumbKey), or end with them. Begin before
      the thumbs change, End once they are the items again; SnapThumbKeys after any other change
      of order. }
    procedure BeginFollowThumbs;
    procedure EndFollowThumbs;
    procedure SnapThumbKeys;
    { #182: a thumb disabled meanwhile is no longer dragged, hovered or (DropDisabledThumbs)
      selected; the final class calls this when an item's Enabled changes. }
    procedure DropDisabledPointer;
    procedure DropDisabledThumbs;
    { #182: around a rebuild of the thumbs from the items, OnChange waits for the end. Fired in
      the middle, a handler's add, delete or value was swallowed by the rebuild still running:
      the thumbs fell out of step with the items, and a later removal raised EListError. }
    procedure BeginDeferChange;
    procedure EndDeferChange;
    procedure Loaded; override;

    { ---- The final classes' data, per thumb and per segment. ---- }
    { False: the thumb is drawn as usual but cannot be pressed, dragged, selected or moved from
      the keyboard -- a press on it does nothing at all. }
    function ThumbEnabled(AIndex: Integer): Boolean; virtual;
    { clDefault = the theme's colour. Anything else replaces the background the theme resolves
      for that thumb (in every state): a thumb's colour is data, like a colour picker's value. }
    function ThumbColor(AIndex: Integer): TColor; virtual;
    { Resolved as TyTrackThumb.<class>; '' = plain TyTrackThumb. }
    function ThumbStyleClass(AIndex: Integer): string; virtual;
    { What the control's hint says while the pointer is over this thumb; '' = the control's own. }
    function ThumbHint(AIndex: Integer): string; virtual;
    { Segment AIndex (0..ThumbCount, see the class comment) is filled when this returns True,
      with the background ATypeKey.AStyleClass resolves to. }
    function SegmentStyle(AIndex: Integer; out ATypeKey, AStyleClass: string): Boolean; virtual;

    { The value axis runs the other way: vertical (Max at the top, as TTyTrackBar) xor Reversed. }
    function Inverted: Boolean;
    { #236. What the frame keeps on each edge (the style's padding, and the wider of the
      border and the focus ring) and the rectangle left for the parts: TTyTrackBar's rule,
      from the same two functions. The ONE place the paint and the hit tests take it from. }
    function FrameInsets(APPI: Integer): TRect;
    function ContentRectIn(const AClient: TRect; APPI: Integer): TRect;
    { Where the track starts on its own axis, in client px. }
    function MainOrigin: Integer;
    { #237. A thumb's length along the track at APPI: --track-thumb-length, this bar's own
      StyleOverride then the theme; every thumb of the bar has it. }
    function ThumbLenAt(APPI: Integer): Integer;
    { Device px of the track along the main axis -- what TyTrackThumbOffset calls AMainLen: the
      length of the content rectangle less the readout strip, so where a thumb is drawn and
      where a press lands come from one number, as on TTyTrackBar. }
    function MainLen: Integer;
    { What the readout shows: the selected thumb's value, else the first thumb's; '' with no
      thumbs. }
    function ValueText: string;
    { Where thumb AIndex's thumb starts along the main axis, in CLIENT px: the track's start
      (MainOrigin) and the thumb's offset on it. It was measured from the track's start
      while that was the control's edge. }
    function ThumbOffset(AIndex: Integer): Integer;
    { The thumb's centre along the main axis, in client px. }
    function ThumbCentre(AIndex: Integer): Integer;
    { Segment AIndex's two ends on a track AMainLen long whose thumbs are AThumbLen long,
      measured from the track's start. What SegmentSpan and the paint both stand on. }
    procedure SpanOnTrack(AIndex, AThumbLen, AMainLen: Integer; out ALow, AHigh: Integer);
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { The bare groove, AGroove in the painter's coordinates (AMainLen long, as MainLen at
      APPI): here TyTrackGroove. Not asked when OnDrawTrack took the track over. }
    procedure PaintGroove(APainter: TTyPainter; const AGroove: TRect; AMainLen, APPI: Integer); virtual;
    { #242. Paints one thumb: asks OnDrawThumb, then draws it as the theme says
      (TyDrawTrackThumb) unless the handler took it. The ONE place a thumb is painted
      from, so a descendant with a thumb of its own overrides this. The parameters are
      the event's. }
    procedure PaintThumb(APainter: TTyPainter; AIndex: Integer; const ARect: TRect;
      const AStyle: TTyStyleSet; AStates: TTyStateSet); virtual;
    procedure Paint; override;
    { ---- Mouse and keyboard. ---- }
    { The value under main-axis position APos (client px), as the thumb's centre would have it. }
    function ValueAt(APos: Integer): Integer;
    { The enabled thumb whose value is nearest AValue, the lower value on a tie; -1 = none. }
    function NearestEnabledThumb(AValue: Integer): Integer;
    { The thumb the keyboard drives: the selected one if it is enabled, else the first enabled
      thumb; -1 = none. }
    function KeyThumb: Integer;
    { The next enabled thumb after AFrom (before it, AForward = False); -1 = none. AFrom may
      be -1 or ThumbCount, just outside the thumbs. }
    function NextEnabledThumb(AFrom: Integer; AForward: Boolean): Integer;
    { Where Tab (AForward) or Shift+Tab goes: the next enabled thumb from the selected one; with
      none selected (#182), the first enabled thumb, or the last for Shift+Tab. -1 = none. }
    function TabThumb(AForward: Boolean): Integer;
    { The modifier keys and mouse buttons held now. CM_WANTSPECIALKEY and CM_ENTER carry none,
      so Shift+Tab is told from Tab, and a click from a key, by asking the keyboard and the
      mouse; virtual so a test can hold them without either. }
    function KeyShiftState: TShiftState; virtual;
    { #182: the Tab key is down now -- the focus came in by Tab or Shift+Tab, not from code
      (SetFocus, the form's ActiveControl). Virtual for the same reason. }
    function TabHeld: Boolean; virtual;
    { Entered by Tab: the first enabled thumb (Shift+Tab: the last) is selected, whatever was
      selected before -- a forward Tab that landed on the last thumb would otherwise leave
      again at once. Entered with a mouse button down: left to the press. Entered from code
      (SetFocus, ActiveControl): the selection stays, and only with none is the near end
      picked. }
    procedure DoEnter; override;
    { The wheel steps the thumb the keyboard drives (selecting it) by LineSize, wheel-up
      increasing, as TTyTrackBar's; an OnMouseWheel* handler that handles it stops the step. }
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #182 (as #147): the capture taken away mid-drag -- a modal dialog opened from an event, a
      switch to another window -- ends the drag at the next move, as a move with no button held
      does. Not at once: LCL lets go of the capture just before a plain button-up too, and that
      release still has to remove a thumb dragged off the track. }
    procedure CaptureChanged; override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Tab / Shift+Tab move between the enabled thumbs; the bar asks for the key only while
      there is a thumb to move to, so after the last (before the first) the form's own Tab
      handling takes the focus on. }
    procedure CMWantSpecialKey(var Message: TLMKey); message CM_WANTSPECIALKEY;
    { Over a thumb that has a hint, the hint is that thumb's; anywhere else the control's own. }
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    { Cross axis only, as TTyTrackBar: the thumb, the ticks and their labels. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { #182: something CalculatePreferredSize reads has changed -- a switch, a size a paint
      measured, the theme: LCL asks again, and AutoSize re-fits. }
    procedure PreferredSizeChanged;
    procedure StyleLayoutChanged; override;
    { #425: the value tip follows a dragged thumb -- shown (or moved, with the new value) while
      one thumb is dragged on the track and PositionToolTip is not tptNone; gone otherwise: no
      drag, a thumb dragged off to be removed, a whole span dragged. }
    procedure UpdatePositionTip;
    { #425: as TTyTrackBar's -- the tip AText beside AThumb (client px); virtual so a test can
      watch the requests without a window on the screen. }
    procedure ShowPositionTip(const AText: string; const AThumb: TRect); virtual;
    procedure HidePositionTip; virtual;

    { ---- The switches (off here; each final class publishes the ones it offers). ---- }
    { A thumb the user moves is not stopped by its neighbours: it goes past them and the
      thumbs are put back in order by value, the moved thumb (its colour, hint, selection)
      going with it to its new index. MinGap does not apply while it is on -- two thumbs may
      sit on one value. Only the user's moves cross: a value set from code still stops at the
      neighbours. Turned off, the thumbs are spaced out by MinGap again (as setting MinGap).
      Wins over Pushable. }
    property AllowCrossing: Boolean read FAllowCrossing write SetAllowCrossing default False;
    { A thumb the user moves into a neighbour's MinGap pushes it along, and that one the next,
      until the chain is against Min / Max. Each pushed thumb is offered to OnThumbChanging
      (refused -- or disabled -- it stops the chain, and the thumbs before it stop MinGap
      short of it) and reports its own OnThumbChange; OnChange fires once at the end. }
    property Pushable: Boolean read FPushable write FPushable default False;
    { The user adds and removes thumbs. A left press on the bare track that OnTrackClick did
      not handle adds one there (MinGap from its neighbours; not past MaxThumbs) and drags it
      on; a thumb dragged off the track by more than the theme's --track-remove-distance is
      drawn as TyTrackThumb.removing and goes when released there (dragged back, it stays);
      Delete removes the selected thumb. A removal is offered to OnThumbRemoving and never
      leaves fewer than MinThumbs. }
    property AllowUserThumbs: Boolean read FAllowUserThumbs write FAllowUserThumbs default False;
    { The fewest thumbs the user can remove down to; 0 = all of them. Code is not held. }
    property MinThumbs: Integer read FMinThumbs write SetMinThumbs default 0;
    { The most thumbs the user can add up to; 0 = no limit. Code is not held. }
    property MaxThumbs: Integer read FMaxThumbs write SetMaxThumbs default 0;
    property OnThumbRemoving: TTyTrackThumbRemovingEvent read FOnThumbRemoving write FOnThumbRemoving;
    { A press on a span the final class names (SpanAtPoint: a range's highlight on the range
      bar), off its thumbs, drags the whole span: its width stays, it stops MinGap short of
      the neighbouring thumbs and at Min / Max, and every step goes through OnThumbChanging
      for both ends (see UserMoveSpan). The press is OnTrackClick's first: handled, nothing
      is dragged. }
    property DraggableRanges: Boolean read FDraggableRanges write FDraggableRanges default False;
  public
    constructor Create(AOwner: TComponent); override;
    { Move one thumb; see the class comment. Out-of-range AIndex raises EListError. }
    procedure SetThumbValue(AIndex, AValue: Integer);
    { Thumb AIndex's HIT rectangle in client coordinates: its length along the track, the whole
      control across it -- the same rectangle TTyTrackBar.ThumbRect gives at Position = its
      value, so a pointer anywhere in the thumb's column grabs it. }
    function ThumbRect(AIndex: Integer): TRect;
    { The thumb under client point (X, Y), by the very rule a left press picks its thumb with
      (the press, the hover and the per-thumb hint all ask this): the thumb whose ThumbRect
      holds the point, the nearest centre where two overlap, the lower value on a tie; -1 =
      none. A disabled thumb counts: it is drawn, so an application may still act on it (a
      context menu's Delete) -- the press itself is what ignores it. }
    function ThumbAtPoint(X, Y: Integer): Integer;
    { Segment AIndex's span along the track at APPI, in client coordinates of the main axis
      (low..high whichever way the bar runs). False for an index outside 0..ThumbCount. Says
      nothing about whether the segment is drawn -- that is SegmentStyle's call. }
    function SegmentSpan(AIndex, APPI: Integer; out ALow, AHigh: Integer): Boolean;
    { The value under client point (X, Y) along the track -- what a thumb dragged there, or a
      press on the groove, takes: Orientation and Reversed followed, Min..Max at the ends and
      beyond them. Only the main axis counts. }
    function ValueAtPoint(X, Y: Integer): Integer;
    { Place / drop hand-placed ticks, drawn while TickStyle = ttsManual; as TTyTrackBar. }
    procedure SetTick(AValue: Integer);
    procedure ClearTicks;
    function TickCount: Integer;
    property ThumbCount: Integer read GetThumbCount;
    { Read-only here: a thumb moves through SetThumbValue or the final class's collection. }
    property ThumbValues[AIndex: Integer]: Integer read GetThumbValue;
    { The thumb the keyboard acts on; -1 = none. Kept within 0..ThumbCount - 1 and on an enabled
      thumb (a disabled one reads -1, and a thumb disabled while selected drops it). A change fires
      OnThumbSelect. }
    property SelectedThumb: Integer read FSelectedThumb write SetSelectedThumb default -1;
    { The thumb being dragged while it is off the track far enough to be removed on release
      (drawn with the removing look); -1 = none. It holds while the bar paints and through
      the drag: back on the track, or released, it is -1 again. }
    property RemovingThumb: Integer read GetRemovingThumb;
    property MinGap: Integer read FMinGap write SetMinGap default 0;
    property Min: Integer read FMin write SetMin default 0;
    property Max: Integer read FMax write SetMax default 100;
    property Orientation: TTyTrackOrientation read FOrientation write SetOrientation default toHorizontal;
    property Reversed: Boolean read FReversed write SetReversed default False;
    property TickMarks: TTyTrackTickMark read FTickMarks write SetTickMarks default ttmBottomRight;
    property TickStyle: TTyTrackTickStyle read FTickStyle write SetTickStyle default ttsAuto;
    property Frequency: Integer read FFrequency write SetFrequency default 1;
    property TickLabels: Boolean read FTickLabels write SetTickLabels default False;
    { The keyboard's steps, as TTyTrackBar's: arrows by LineSize, PageUp / PageDown by PageSize. }
    property LineSize: Integer read FLineSize write SetLineSize default 1;
    property PageSize: Integer read FPageSize write SetPageSize default 10;
    { The value beside the track (right end when horizontal, bottom when vertical), as
      TTyTrackBar's: the selected thumb's, else the first thumb's. The strip is as wide as the
      wider of Min and Max, so the track does not change length as the value changes. Off by
      default. }
    property ShowValue: Boolean read FShowValue write SetShowValue default False;
    property OnFormatTickLabel: TTyTrackTickLabelEvent read FOnFormatTickLabel write SetOnFormatTickLabel;
    property TabStop default True;
    property OnThumbChange: TTyTrackThumbEvent read FOnThumbChange write FOnThumbChange;
    { The user is about to move a thumb; see TTyTrackThumbChangingEvent. A thumb whose moves
      the handler refuses is still pressed, selected and driven by the keyboard as usual -- it
      just does not move. }
    property OnThumbChanging: TTyTrackThumbChangingEvent read FOnThumbChanging write FOnThumbChanging;
    property OnThumbSelect: TTyTrackThumbEvent read FOnThumbSelect write FOnThumbSelect;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnDrawTrack: TTyTrackDrawEvent read FOnDrawTrack write SetOnDrawTrack;
    property OnDrawThumb: TTyTrackDrawThumbEvent read FOnDrawThumb write SetOnDrawThumb;
    property OnDrawSegment: TTyTrackDrawSegmentEvent read FOnDrawSegment write SetOnDrawSegment;
    { A left press on the track off every thumb; see TTyTrackClickEvent. Only the first press
      of a multi-click asks -- a double-click is one click, not two. When that press was
      handled, the further presses of the multi-click (ssDouble ...) do nothing; when it was
      not, they act as usual without asking. }
    property OnTrackClick: TTyTrackClickEvent read FOnTrackClick write FOnTrackClick;
    { #425: TTyTrackBar's value tip, for the thumb being dragged -- see
      TTyTrackBar.PositionToolTip, PositionToolTipFormat and OnFormatPositionToolTip. A whole
      range dragged (DraggableRanges) shows none: it is two values. }
    property PositionToolTip: TTyTrackPositionToolTip read FPositionToolTip
      write FPositionToolTip default tptNone;
    property PositionToolTipFormat: string read FPositionToolTipFormat write FPositionToolTipFormat;
    property OnFormatPositionToolTip: TTyTrackFormatValueEvent read FOnFormatPositionToolTip
      write FOnFormatPositionToolTip;
    { #425: what the tip says for AValue: PositionToolTipFormat, then OnFormatPositionToolTip. }
    function PositionToolTipText(AValue: Integer): string;
  end;

  TTyCustomRangeTrackBar = class;

  { One range of TTyRangeTrackBar: its two thumbs. Low and High read what the thumbs show; set
    them and the thumb moves through SetThumbValue -- clamped as a drag is -- so it stops
    MinGap short of its neighbours and inside Min..Max, and OnThumbChange / OnChange fire
    (OnThumbChanging does not: this is code, not the user). Between Ranges.BeginUpdate and EndUpdate, and while a form is read, the values are kept as
    given and the whole set is sorted out at EndUpdate / Loaded. A range added at the end takes
    the stretch after the last one, up to Max (Min..Max for the first). }
  TTyTrackRange = class(TCollectionItem)
  private
    FLow, FHigh: Integer;
    function Bar: TTyCustomRangeTrackBar;
    procedure SetLow(AValue: Integer);
    procedure SetHigh(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
  published
    property Low: Integer read FLow write SetLow;
    property High: Integer read FHigh write SetHigh;
  end;

  TTyTrackRanges = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): TTyTrackRange;
    procedure SetItem(AIndex: Integer; AValue: TTyTrackRange);
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AOwner: TTyCustomRangeTrackBar);
    function Add: TTyTrackRange;
    property Items[AIndex: Integer]: TTyTrackRange read GetItem write SetItem; default;
  end;

  { One or more ranges on one track (#36). Each range is two thumbs, so the thumbs run
    [Low0, High0, Low1, High1, ...]: the ranges never overlap, and MinGap holds inside a range
    and between two of them alike. A form whose ranges are out of order, overlap or have
    Low > High is sorted when it has been read: the values are sorted as one list and paired
    off again. The span of each range is drawn as TTyTrackBar draws its selection
    (TyTrackSelection, centre of the Low thumb to centre of the High thumb); between two ranges
    the bare groove shows.

    A new bar has one range, 25..75, so a bar dropped on a form shows one. A bar whose ranges
    were all removed says so in its form file (NoRanges), or reading it back would bring that
    default range back: the reader adds to a collection without emptying it when the list it
    reads is empty. }
  TTyCustomRangeTrackBar = class(TTyMultiTrackBarBase)
  private
    FRanges: TTyTrackRanges;
    { Set while the items are being put in order: the moves that makes report back through the
      collection and must not start it over. }
    FSyncing: Boolean;
    { The ID of the range behind SelectedThumb (-1 = none) and which end of it: when the ranges
      are put in order the selection follows its thumb rather than staying at the old index. }
    FSelectedID: Integer;
    FSelectedHigh: Boolean;
    FNewRangeWidth: Integer;
    function GetAllowUserRanges: Boolean;
    procedure SetAllowUserRanges(AValue: Boolean);
    procedure SetNewRangeWidth(AValue: Integer);
    procedure SetRanges(AValue: TTyTrackRanges);
    { Stable insertion sort of the items by their lower end. }
    procedure SortRangeItems;
    procedure RememberSelection(AIndex: Integer);
    function GetLowValue: Integer;
    procedure SetLowValue(AValue: Integer);
    function GetHighValue: Integer;
    procedure SetHighValue(AValue: Integer);
    procedure ReadNoRanges(Reader: TReader);
    procedure WriteNoRanges(Writer: TWriter);
  protected
    function GetStyleTypeKey: string; override;
    { #182 (as #192 for the other two bars): a track bar has no children to size, so 4.0 does
      not publish ChildSizing; a form saved by 3.x that sets it opens, and the value is read
      past (TTyRetiredPaths). }
    procedure ReadState(Reader: TReader); override;
    { True while a range's value is kept as given rather than moved through SetThumbValue: a
      form being read, Ranges between BeginUpdate and EndUpdate, the thumbs not (yet) the
      ranges' -- see TTyTrackRange. }
    function RangesHeldRaw: Boolean;
    { The collection changed shape (a range added, removed, moved, assigned): the items are put
      in order and the thumbs rebuilt from the ranges' values and normalized. The selected thumb
      stays selected -- the same end of the same range -- wherever that puts it; its range
      removed, nothing is selected. }
    procedure RangesChanged;
    procedure ValuesChanged; override;
    function HoldThumbValue(AIndex, AValue: Integer): Boolean; override;
    { #182: an end crosses only its own range's other end (the two swap, the range stays the
      same item); it stops MinGap short of the neighbouring ranges, as without AllowCrossing,
      so the ends are never paired off into other ranges. }
    function ClampCrossing(AIndex, AValue: Integer): Integer; override;
    function ThumbKey(AIndex: Integer): Integer; override;
    procedure DoThumbSelect(AIndex: Integer); override;
    procedure Loaded; override;
    procedure DefineProperties(Filer: TFiler); override;
    { The odd segments -- Low to High of each range -- in the selection's colour. }
    function SegmentStyle(AIndex: Integer; out ATypeKey, AStyleClass: string): Boolean; override;
    { A range bar does not take single thumbs: nothing is added. }
    function AddUserThumb(AValue: Integer): Integer; override;
    { A range, NewRangeWidth wide and centred on AValue, cut to the free stretch between the
      neighbouring ranges (MinGap from each) and Min..Max; none when the press is inside a
      range or what is left is narrower than MinGap. The index of its lower end. }
    function UserAddThumb(AValue: Integer): Integer; override;
    { False: the new range is centred on the press, so the press drags it whole
      (DraggableRanges) or only selects its lower end. }
    function DragsAnAddedThumb: Boolean; override;
    { The range whose highlight -- lower thumb's centre to upper thumb's centre, as painted --
      holds the point along the track. }
    function SpanAtPoint(X, Y: Integer): Integer; override;
    { Both ends of the range being removed, and its span. }
    function DrawnRemoving(AIndex: Integer): Boolean; override;
    function SegmentDrawnRemoving(AIndex: Integer): Boolean; override;
    { The whole range the thumb is an end of. }
    procedure RemoveThumb(AIndex: Integer); override;
    { The user adds and removes ranges -- AllowUserThumbs under the range bar's name. A left
      press on the bare track that OnTrackClick did not handle adds a range there (see
      UserAddThumb); either end dragged off the track by more than --track-remove-distance
      shows the whole range as removing and removes it on release, and Delete removes the
      range of the selected end. OnThumbRemoving is asked first, with the end's index. }
    property AllowUserRanges: Boolean read GetAllowUserRanges write SetAllowUserRanges default False;
    { How wide (in values) a range the user adds is, before it is cut to the room it is in. }
    property NewRangeWidth: Integer read FNewRangeWidth write SetNewRangeWidth default 10;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Ranges: TTyTrackRanges read FRanges write SetRanges;
    { The first range's ends. With no range they read 0, and setting one adds a range first. }
    property LowValue: Integer read GetLowValue write SetLowValue;
    property HighValue: Integer read GetHighValue write SetHighValue;
  end;

  TTyRangeTrackBar = class(TTyCustomRangeTrackBar)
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
    property Min;
    property Max;
    property Orientation;
    property Reversed;
    property TickMarks;
    property TickStyle;
    property Frequency;
    property LineSize;
    property PageSize;
    property OnChange;
    property Align;
    property Anchors;
    property TickLabels;
    property OnFormatTickLabel;
    property MinGap;
    property Ranges;
    property OnThumbChange;
    property OnThumbSelect;
    property ShowValue;
    property OnDrawTrack;
    property OnDrawThumb;
    property OnTrackClick;
    property OnDrawSegment;
    property OnThumbChanging;
    property AllowCrossing;
    property Pushable;
    property AllowUserRanges;
    property DraggableRanges;
    property NewRangeWidth;
    property OnThumbRemoving;
    property PositionToolTip;
    property PositionToolTipFormat;
    property OnFormatPositionToolTip;
  end;

  TTyCustomMultiTrackBar = class;

  { One thumb of TTyMultiTrackBar. Value reads where the thumb is; set it and the thumb moves
    through SetThumbValue -- clamped as a drag is -- so it stops MinGap short of its neighbours
    and inside Min..Max, and OnThumbChange / OnChange fire (OnThumbChanging does not: this is
    code, not the user). Between Thumbs.BeginUpdate and
    EndUpdate, and while a form is read, values are kept as given; at EndUpdate / Loaded the
    thumbs are put in order by value, each keeping its Color, Hint, Enabled and StyleClass. A
    thumb added at the end starts at Max.

    Color: clDefault follows the theme; any other colour is the thumb's own (data, like a colour
    picker's value) and replaces the background the theme resolves for it in every state.
    Enabled False: drawn as usual, but it cannot be pressed, dragged, selected or moved from the
    keyboard. StyleClass: resolved as TyTrackThumb.<class>. Hint: the control's hint while the
    pointer is over this thumb. }
  TTyTrackThumbItem = class(TCollectionItem)
  private
    FValue: Integer;
    FColor: TColor;
    FHint: TTranslateString;
    FEnabled: Boolean;
    FStyleClass: string;
    function Bar: TTyCustomMultiTrackBar;
    procedure SetValue(AValue: Integer);
    procedure SetColor(AValue: TColor);
    procedure SetHint(const AValue: TTranslateString);
    procedure SetEnabled(AValue: Boolean);
    procedure SetStyleClass(const AValue: string);
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
  published
    property Value: Integer read FValue write SetValue;
    property Color: TColor read FColor write SetColor default clDefault;
    property Hint: TTranslateString read FHint write SetHint;
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    property StyleClass: string read FStyleClass write SetStyleClass;
  end;

  TTyTrackThumbs = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): TTyTrackThumbItem;
    procedure SetItem(AIndex: Integer; AValue: TTyTrackThumbItem);
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AOwner: TTyCustomMultiTrackBar);
    function Add: TTyTrackThumbItem;
    property Items[AIndex: Integer]: TTyTrackThumbItem read GetItem write SetItem; default;
  end;

  { How one stretch of groove between two thumbs is drawn: segment I runs from thumb I - 1 to
    thumb I (segment 0 from the Min end to the first thumb, the last one from the last thumb to
    the Max end). A StyleClass fills it with the background TyTrackSegment.<class> resolves to;
    '' -- or no item for that segment -- leaves the bare groove. }
  TTyTrackSegmentItem = class(TCollectionItem)
  private
    FStyleClass: string;
    procedure SetStyleClass(const AValue: string);
  public
    procedure Assign(Source: TPersistent); override;
  published
    property StyleClass: string read FStyleClass write SetStyleClass;
  end;

  TTyTrackSegments = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): TTyTrackSegmentItem;
    procedure SetItem(AIndex: Integer; AValue: TTyTrackSegmentItem);
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AOwner: TTyCustomMultiTrackBar);
    function Add: TTyTrackSegmentItem;
    property Items[AIndex: Integer]: TTyTrackSegmentItem read GetItem write SetItem; default;
  end;

  { Several values on one track (#36), each thumb with its own colour, hint, enabled state and
    style class (Thumbs), and the stretches between them styled per segment (Segments). The
    items are the thumbs in order: Thumbs[i] is ThumbValues[i].

    A new bar has three thumbs, 25, 50 and 75, and no segment style. A bar whose thumbs were all
    removed says so in its form file (NoThumbs), or reading it back would bring the three back:
    the reader adds to a collection without emptying it when the list it reads is empty. }
  TTyCustomMultiTrackBar = class(TTyMultiTrackBarBase)
  private
    FThumbs: TTyTrackThumbs;
    FSegments: TTyTrackSegments;
    { Set while the items are being put in order and handed to the thumbs: the moves that makes
      report back through the collection and must not start it over. }
    FSyncing: Boolean;
    { The ID of the item behind SelectedThumb (-1 = none): when the items are put in order the
      selection follows its thumb to its new place rather than staying at the old index. }
    FSelectedID: Integer;
    procedure SetThumbs(AValue: TTyTrackThumbs);
    procedure SetSegments(AValue: TTyTrackSegments);
    procedure ReadNoThumbs(Reader: TReader);
    procedure WriteNoThumbs(Writer: TWriter);
    { Stable insertion sort of the items by value. }
    procedure SortThumbItems;
    procedure PushThumbItems;
  protected
    function GetStyleTypeKey: string; override;
    { True while an item's value is kept as given rather than moved through SetThumbValue: a
      form being read, Thumbs between BeginUpdate and EndUpdate, the thumbs not (yet) the
      items' -- see TTyTrackThumbItem. }
    function ThumbsHeldRaw: Boolean;
    { The collection changed shape (a thumb added, removed, moved, assigned): the items are put
      in order by value and the thumbs rebuilt from them. The selected thumb stays selected
      wherever that puts it; removed, nothing is selected. }
    procedure ThumbsChanged;
    procedure ThumbIndexMoved(AFrom, ATo: Integer); override;
    function ThumbKey(AIndex: Integer): Integer; override;
    { A new item at AValue that follows the theme (Color clDefault, no hint or class). }
    function AddUserThumb(AValue: Integer): Integer; override;
    procedure RemoveThumb(AIndex: Integer); override;
    procedure ValuesChanged; override;
    function HoldThumbValue(AIndex, AValue: Integer): Boolean; override;
    procedure DoThumbSelect(AIndex: Integer); override;
    procedure Loaded; override;
    procedure DefineProperties(Filer: TFiler); override;
    function ThumbEnabled(AIndex: Integer): Boolean; override;
    function ThumbColor(AIndex: Integer): TColor; override;
    function ThumbStyleClass(AIndex: Integer): string; override;
    function ThumbHint(AIndex: Integer): string; override;
    function SegmentStyle(AIndex: Integer; out ATypeKey, AStyleClass: string): Boolean; override;
    { #192: a track bar has no children to size, so 4.0 does not publish ChildSizing; a form saved
      by 3.x that sets it opens, and the value is read past (TTyRetiredPaths). }
    procedure ReadState(Reader: TReader); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Thumbs: TTyTrackThumbs read FThumbs write SetThumbs;
    property Segments: TTyTrackSegments read FSegments write SetSegments;
  end;

  TTyMultiTrackBar = class(TTyCustomMultiTrackBar)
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
    property Min;
    property Max;
    property Orientation;
    property Reversed;
    property TickMarks;
    property TickStyle;
    property Frequency;
    property LineSize;
    property PageSize;
    property OnChange;
    property Align;
    property Anchors;
    property TickLabels;
    property OnFormatTickLabel;
    property MinGap;
    property Thumbs;
    property Segments;
    property OnThumbChange;
    property OnThumbSelect;
    property ShowValue;
    property OnDrawTrack;
    property OnDrawThumb;
    property OnTrackClick;
    property OnDrawSegment;
    property OnThumbChanging;
    property AllowCrossing;
    property Pushable;
    property AllowUserThumbs;
    property MinThumbs;
    property MaxThumbs;
    property OnThumbRemoving;
    property PositionToolTip;
    property PositionToolTipFormat;
    property OnFormatPositionToolTip;
  end;

  { A gradient's stops in order: each one's colour and where it sits, 0..1 along the gradient. }
  TTyGradStops = array of TTyGradStop;

  { The user double-clicked stop AIndex to give it another colour. AColor is its colour now;
    AHandled := True and the bar opens no dialog: the stop takes AColor as the handler leaves
    it (unchanged = nothing changes). Not handled, the colour dialog opens on AColor. }
  TTyEditStopColorEvent = procedure(Sender: TObject; AIndex: Integer; var AColor: TColor;
    var AHandled: Boolean) of object;

  { A gradient editor on a track (#36): the thumbs are the colour stops -- Thumbs[i].Value
    where the stop sits, Thumbs[i].Color its colour -- and the groove is painted as the
    gradient they make, from the centre of a thumb at Min to the centre of one at Max: before
    the first stop the first colour goes on, after the last the last. Gradient and
    GradientFill hand the same gradient to the application, so a preview drawn with
    TTyPainter.FillBackground(R, GradientFill) is the track's picture.

    A stop whose Color is clDefault has no colour of its own: it is not part of the gradient
    (its thumb follows the theme). OnDrawTrack takes the whole track over as on the other bars.

    The user edits it as a gradient editor works: a press on the bare track adds a stop there
    in the colour the gradient already has at that point, so adding one changes nothing until
    it is moved or given another colour; stops pass each other (AllowCrossing) and may share a
    value; one dragged off the track goes on release, down to two (MinThumbs); a double-click
    on a stop edits its colour (OnEditStopColor, else the colour dialog). Each switch can be
    turned off. A user's colour edit fires OnChange, as an added, moved or removed stop does.

    A new bar has two stops: black at Min, white at Max. }
  TTyCustomGradientTrackBar = class(TTyCustomMultiTrackBar)
  private
    FOnEditStopColor: TTyEditStopColorEvent;
    { The colour the gradient shows at AValue, from the stops with a colour of their own (the
      last one at AValue where several share it); clDefault when none has one. }
    function ColorAtValue(AValue: Integer): TColor;
    { The direction the track's value axis runs on the painter, as a gradient angle. }
    function TrackAngle: Single;
  protected
    function GetStyleTypeKey: string; override;
    { The stop's own class and TyTrackStopClass: the theme's edge for a stop. }
    function ThumbStyleClass(AIndex: Integer): string; override;
    { The new stop takes the colour the gradient has where it goes. }
    function AddUserThumb(AValue: Integer): Integer; override;
    { The groove as the stops' gradient (GradientFill), the first and last colours carried on
      to the ends, its border as the theme draws it; the bare groove with no stop coloured. }
    procedure PaintGroove(APainter: TTyPainter; const AGroove: TRect; AMainLen, APPI: Integer); override;
    { A double-click on an enabled stop edits its colour (EditStopColor). }
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { OnEditStopColor, then -- not handled -- ExecuteColorDialog; a colour that differs is
      given to the stop and OnChange fires. }
    procedure EditStopColor(AIndex: Integer); virtual;
    { The colour dialog (TTyColorDialog) opened on AColor; True with the colour picked, False
      when it was cancelled. Virtual so a test (or an application) can answer without one. }
    function ExecuteColorDialog(var AColor: TColor): Boolean; virtual;
    property AllowCrossing default True;
    property AllowUserThumbs default True;
    property MinThumbs default 2;
    property OnEditStopColor: TTyEditStopColorEvent read FOnEditStopColor write FOnEditStopColor;
  public
    constructor Create(AOwner: TComponent); override;
    { The stops with a colour of their own, in order of value (stops on one value in their
      order in Thumbs), each with its position: (Value - Min) / (Max - Min), 0..1. }
    function Gradient: TTyGradStops;
    { Gradient as a fill FillBackground draws: no stops = tfkNone, one = tfkSolid, more = a
      linear gradient at AAngleDeg (0 = Min at the left, 90 = Min at the top), the stops as
      they are. Two stops at exactly 0 and 1 take the painter's two-colour path; it blends in
      plain sRGB like the stop-by-stop path, so adding a stop between them changes no pixel
      by more than rounding. }
    function GradientFill(AAngleDeg: Single = 0): TTyFill;
  end;

  TTyGradientTrackBar = class(TTyCustomGradientTrackBar)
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
    property Min;
    property Max;
    property Orientation;
    property Reversed;
    property TickMarks;
    property TickStyle;
    property Frequency;
    property LineSize;
    property PageSize;
    property OnChange;
    property Align;
    property Anchors;
    property TickLabels;
    property OnFormatTickLabel;
    property MinGap;
    property Thumbs;
    property OnThumbChange;
    property OnThumbSelect;
    property ShowValue;
    property OnDrawTrack;
    property OnDrawThumb;
    property OnTrackClick;
    property OnDrawSegment;
    property OnThumbChanging;
    property AllowCrossing;
    property AllowUserThumbs;
    property MinThumbs;
    property MaxThumbs;
    property OnThumbRemoving;
    property OnEditStopColor;
    property PositionToolTip;
    property PositionToolTipFormat;
    property OnFormatPositionToolTip;
  end;

implementation

uses
  tyControls.StyleModel, tyControls.Dialogs.Color;

{ TTyMultiTrackBarBase }

constructor TTyMultiTrackBarBase.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := True;
  FMin := 0;
  FMax := 100;
  FMinGap := 0;
  FSelectedThumb := -1;
  FDragThumb := -1;
  FHoverThumb := -1;
  FDragSpan := -1;
  FPressChanges := -1;
  FOrientation := toHorizontal;
  FTickMarks := ttmBottomRight;
  FTickStyle := ttsAuto;
  FFrequency := 1;
  FLineSize := 1;
  FPageSize := 10;
  Width := 160;
  Height := TyDensityHeight(ActiveController, 24);
end;

function TTyMultiTrackBarBase.GetStyleTypeKey: string;
begin
  { The final classes get keys of their own, parented to this one. }
  Result := 'TyTrackBar';
end;

function TTyMultiTrackBarBase.GetThumbCount: Integer;
begin
  Result := Length(FValues);
end;

procedure TTyMultiTrackBarBase.CheckIndex(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Length(FValues)) then
    raise EListError.CreateFmt('%s: thumb index %d out of bounds (%d thumbs)',
      [ClassName, AIndex, Length(FValues)]);
end;

function TTyMultiTrackBarBase.GetThumbValue(AIndex: Integer): Integer;
begin
  CheckIndex(AIndex);
  Result := FValues[AIndex];
end;

function TTyMultiTrackBarBase.EffectiveGap: Integer;
var
  n: Integer;
  span: Int64;
begin
  { Crossing thumbs may share a value: no gap to keep. }
  if FAllowCrossing then Exit(0);
  Result := FMinGap;
  n := Length(FValues);
  if n < 2 then Exit;
  span := Int64(FMax) - FMin;
  if span < 0 then span := 0;
  if Int64(n - 1) * FMinGap > span then
    Result := span div (n - 1);
end;

procedure TTyMultiTrackBarBase.Normalize(AFire: Boolean);
var
  v, old: array of Integer;
  n, i, j, k, gap, lo, hi: Integer;
  moved: Boolean;
begin
  n := Length(FValues);
  if n = 0 then Exit;
  old := Copy(FValues);
  v := Copy(FValues);
  lo := FMin;
  hi := FMax;
  if hi < lo then hi := lo;       // a range set inside out holds every thumb at Min
  { Sorted: insertion sort, stable, linear on what is already in order. }
  for i := 1 to n - 1 do
  begin
    k := v[i];
    j := i - 1;
    while (j >= 0) and (v[j] > k) do
    begin
      v[j + 1] := v[j];
      Dec(j);
    end;
    v[j + 1] := k;
  end;
  gap := EffectiveGap;
  for i := 0 to n - 1 do
  begin
    if v[i] < lo then v[i] := lo;
    if v[i] > hi then v[i] := hi;
  end;
  { Pushed apart left to right ... }
  for i := 1 to n - 1 do
    if v[i] < v[i - 1] + gap then v[i] := v[i - 1] + gap;
  { ... and back from Max where that ran past it. (n - 1) * gap <= hi - lo, so the first thumb
    cannot be pushed below Min. }
  if v[n - 1] > hi then v[n - 1] := hi;
  for i := n - 2 downto 0 do
    if v[i] > v[i + 1] - gap then v[i] := v[i + 1] - gap;
  FValues := v;
  ValuesChanged;
  if not AFire then Exit;
  moved := False;
  for i := 0 to n - 1 do
    if v[i] <> old[i] then
    begin
      moved := True;
      DoThumbChange(i);
    end;
  if moved then
  begin
    Invalidate;
    DoChange;
  end;
end;

procedure TTyMultiTrackBarBase.SetThumbValues(const AValues: array of Integer);
var
  old: array of Integer;
  i: Integer;
  same: Boolean;
begin
  old := Copy(FValues);
  SetLength(FValues, Length(AValues));
  for i := 0 to High(AValues) do
    FValues[i] := AValues[i];
  if FDragThumb >= Length(FValues) then FDragThumb := -1;
  if FHoverThumb >= Length(FValues) then FHoverThumb := -1;
  if FSelectedThumb >= Length(FValues) then
  begin
    if csLoading in ComponentState then FSelectedThumb := -1
    else SetSelectedThumb(-1);
  end;
  if csLoading in ComponentState then Exit;
  Normalize(False);
  same := Length(old) = Length(FValues);
  if same then
    for i := 0 to High(old) do
      if old[i] <> FValues[i] then
      begin
        same := False;
        Break;
      end;
  if same then Exit;
  Invalidate;
  if FDeferChange > 0 then FChangePending := True else DoChange;
end;

function TTyMultiTrackBarBase.ThumbKey(AIndex: Integer): Integer;
begin
  Result := -1;
end;

procedure TTyMultiTrackBarBase.SnapThumbKeys;
var
  i: Integer;
begin
  SetLength(FThumbKeys, Length(FValues));
  for i := 0 to High(FThumbKeys) do FThumbKeys[i] := ThumbKey(i);
end;

procedure TTyMultiTrackBarBase.BeginFollowThumbs;

  function KeyOf(AIndex: Integer): Integer;
  begin
    if (AIndex >= 0) and (AIndex < Length(FThumbKeys)) then Result := FThumbKeys[AIndex]
    else Result := -1;
  end;

begin
  FHeldDrag := KeyOf(FDragThumb);
  FHeldSpan := KeyOf(FDragSpan);
  FHeldHover := KeyOf(FHoverThumb);
end;

procedure TTyMultiTrackBarBase.EndFollowThumbs;

  function IndexOf(AKey: Integer): Integer;
  var
    i: Integer;
  begin
    if AKey >= 0 then
      for i := 0 to High(FValues) do
        if ThumbKey(i) = AKey then Exit(i);
    Result := -1;
  end;

begin
  if FDragThumb >= 0 then FDragThumb := IndexOf(FHeldDrag);
  if FDragSpan >= 0 then FDragSpan := IndexOf(FHeldSpan);
  if FHoverThumb >= 0 then FHoverThumb := IndexOf(FHeldHover);
  if FDragThumb < 0 then FRemoving := False;
  DropDisabledPointer;
  SnapThumbKeys;
end;

procedure TTyMultiTrackBarBase.DropDisabledPointer;
begin
  if (FDragThumb >= 0) and not ThumbEnabled(FDragThumb) then
  begin
    FDragThumb := -1;
    FRemoving := False;
  end;
  if (FDragSpan >= 0) and not (ThumbEnabled(FDragSpan) and ThumbEnabled(FDragSpan + 1)) then
    FDragSpan := -1;
  if (FHoverThumb >= 0) and not ThumbEnabled(FHoverThumb) then FHoverThumb := -1;
end;

procedure TTyMultiTrackBarBase.DropDisabledThumbs;
begin
  DropDisabledPointer;
  if (FSelectedThumb >= 0) and (FSelectedThumb < Length(FValues))
     and not ThumbEnabled(FSelectedThumb) then
    SelectedThumb := -1;
end;

procedure TTyMultiTrackBarBase.BeginDeferChange;
begin
  Inc(FDeferChange);
end;

procedure TTyMultiTrackBarBase.EndDeferChange;
begin
  if FDeferChange > 0 then Dec(FDeferChange);
  if (FDeferChange = 0) and FChangePending then
  begin
    FChangePending := False;
    DoChange;
  end;
end;

function TTyMultiTrackBarBase.ClampThumbValue(AIndex, AValue: Integer): Integer;
var
  lo, hi, gap, n: Integer;
begin
  n := Length(FValues);
  gap := EffectiveGap;
  lo := FMin;
  hi := FMax;
  if hi < lo then hi := lo;
  { Between both neighbours, each kept MinGap away. }
  if (AIndex > 0) and (FValues[AIndex - 1] + gap > lo) then lo := FValues[AIndex - 1] + gap;
  if (AIndex < n - 1) and (FValues[AIndex + 1] - gap < hi) then hi := FValues[AIndex + 1] - gap;
  if AValue > hi then AValue := hi;
  if AValue < lo then AValue := lo;
  Result := AValue;
end;

procedure TTyMultiTrackBarBase.ApplyThumbValue(AIndex, AValue: Integer);
begin
  if FValues[AIndex] = AValue then Exit;
  FValues[AIndex] := AValue;
  ValuesChanged;
  Invalidate;
  DoThumbChange(AIndex);
  DoChange;
end;

procedure TTyMultiTrackBarBase.SetThumbValue(AIndex, AValue: Integer);
begin
  CheckIndex(AIndex);
  { Reading a form: keep the value as listed; Loaded sorts it out. }
  if csLoading in ComponentState then
  begin
    FValues[AIndex] := AValue;
    Exit;
  end;
  if HoldThumbValue(AIndex, AValue) then Exit;
  ApplyThumbValue(AIndex, ClampThumbValue(AIndex, AValue));
end;

procedure TTyMultiTrackBarBase.UserMoveThumb(AIndex, AValue: Integer);
var
  v: Integer;
  allow: Boolean;
begin
  if (AIndex < 0) or (AIndex >= Length(FValues)) then Exit;
  { Nobody drags a form that is being read; should a move arrive then, it is stored as read. }
  if csLoading in ComponentState then
  begin
    SetThumbValue(AIndex, AValue);
    Exit;
  end;
  if FAllowCrossing then
  begin
    UserCrossThumb(AIndex, AValue);
    Exit;
  end;
  if FPushable then
  begin
    UserPushThumb(AIndex, AValue);
    Exit;
  end;
  v := ClampThumbValue(AIndex, AValue);
  { Only a move that would move the thumb is offered. }
  if v = FValues[AIndex] then Exit;
  allow := True;
  DoThumbChanging(AIndex, v, allow);
  if not allow then Exit;
  { The handler may have added or removed thumbs: the index may be gone, and the neighbours
    the answer is held between are the ones there are now. }
  if AIndex >= Length(FValues) then Exit;
  ApplyThumbValue(AIndex, ClampThumbValue(AIndex, v));
end;

procedure TTyMultiTrackBarBase.DoThumbChanging(AIndex: Integer; var AValue: Integer;
  var AAllow: Boolean);
begin
  if Assigned(FOnThumbChanging) then FOnThumbChanging(Self, AIndex, AValue, AAllow);
end;

{ Where index AX is after the thumb at AFrom has moved to ATo, the ones between shifting up
  or down by one; -1 stays -1. }
function MovedIndex(AX, AFrom, ATo: Integer): Integer;
begin
  Result := AX;
  if AX < 0 then Exit;
  if AX = AFrom then Result := ATo
  else if (AFrom < ATo) and (AX > AFrom) and (AX <= ATo) then Result := AX - 1
  else if (ATo < AFrom) and (AX >= ATo) and (AX < AFrom) then Result := AX + 1;
end;

function TTyMultiTrackBarBase.ClampCrossing(AIndex, AValue: Integer): Integer;
var
  lo, hi: Integer;
begin
  lo := FMin;
  hi := FMax;
  if hi < lo then hi := lo;
  { Min..Max only: the neighbours do not hold it. }
  Result := AValue;
  if Result > hi then Result := hi;
  if Result < lo then Result := lo;
end;

procedure TTyMultiTrackBarBase.UserCrossThumb(AIndex, AValue: Integer);
var
  v, j, n, sel: Integer;
  allow: Boolean;
begin
  v := ClampCrossing(AIndex, AValue);
  if v = FValues[AIndex] then Exit;
  allow := True;
  DoThumbChanging(AIndex, v, allow);
  if not allow then Exit;
  n := Length(FValues);
  if AIndex >= n then Exit;
  v := ClampCrossing(AIndex, v);
  if v = FValues[AIndex] then Exit;
  { Into its place by value: past every thumb it went beyond, not past one it only reached
    (a stable order, so equal values keep their order). }
  j := AIndex;
  while (j > 0) and (FValues[j - 1] > v) do
  begin
    FValues[j] := FValues[j - 1];
    Dec(j);
  end;
  while (j < n - 1) and (FValues[j + 1] < v) do
  begin
    FValues[j] := FValues[j + 1];
    Inc(j);
  end;
  FValues[j] := v;
  sel := FSelectedThumb;
  if j <> AIndex then
  begin
    ThumbIndexMoved(AIndex, j);
    SnapThumbKeys;
    FDragThumb := MovedIndex(FDragThumb, AIndex, j);
    FHoverThumb := MovedIndex(FHoverThumb, AIndex, j);
    FSelectedThumb := MovedIndex(FSelectedThumb, AIndex, j);
  end;
  ValuesChanged;
  Invalidate;
  { The selection went with its thumb: reported at its new index, before the move itself. }
  if FSelectedThumb <> sel then DoThumbSelect(FSelectedThumb);
  DoThumbChange(j);
  DoChange;
end;

function TTyMultiTrackBarBase.PushRoom(AIndex: Integer; AUp: Boolean): Integer;
var
  gap, lo, hi, j: Integer;
begin
  gap := EffectiveGap;
  lo := FMin;
  hi := FMax;
  if hi < lo then hi := lo;
  if AUp then
  begin
    Result := hi - (High(FValues) - AIndex) * gap;
    for j := AIndex + 1 to High(FValues) do
      if not ThumbEnabled(j) then
      begin
        Result := FValues[j] - (j - AIndex) * gap;
        Break;
      end;
  end
  else
  begin
    Result := lo + AIndex * gap;
    for j := AIndex - 1 downto 0 do
      if not ThumbEnabled(j) then
      begin
        Result := FValues[j] + (AIndex - j) * gap;
        Break;
      end;
  end;
end;

function TTyMultiTrackBarBase.ClampPushed(AIndex, AValue: Integer): Integer;
var
  r: Integer;
begin
  Result := AValue;
  r := PushRoom(AIndex, True);
  if Result > r then Result := r;
  r := PushRoom(AIndex, False);
  if Result < r then Result := r;
end;

procedure TTyMultiTrackBarBase.UserPushThumb(AIndex, AValue: Integer);
var
  old, nv, order: array of Integer;
  n, gap, v, w, need, j, k, cnt: Integer;
  allow, up, moved: Boolean;
begin
  v := ClampPushed(AIndex, AValue);
  if v = FValues[AIndex] then Exit;
  allow := True;
  DoThumbChanging(AIndex, v, allow);
  if not allow then Exit;
  if AIndex >= Length(FValues) then Exit;
  v := ClampPushed(AIndex, v);
  if v = FValues[AIndex] then Exit;
  n := Length(FValues);
  gap := EffectiveGap;
  up := v > FValues[AIndex];
  nv := Copy(FValues);
  nv[AIndex] := v;
  order := nil;
  SetLength(order, n);
  order[0] := AIndex;
  cnt := 1;
  { Along the chain, each thumb asked -- while every thumb is still where it was -- before it
    is pushed; the first one that will not go is a wall the ones before it stop MinGap short
    of. A handler may push its thumb further than it has to (no further than the chain has
    room for). }
  j := AIndex;
  while True do
  begin
    if up then Inc(j) else Dec(j);
    if (j < 0) or (j >= n) then Break;
    if up then need := nv[j - 1] + gap else need := nv[j + 1] - gap;
    if (up and (FValues[j] >= need)) or (not up and (FValues[j] <= need)) then Break;
    { Never a disabled thumb: ClampPushed / PushRoom kept the chain MinGap short of it. }
    w := need;
    allow := True;
    DoThumbChanging(j, w, allow);
    { The handler changed the thumbs: nothing of this push is left to apply. }
    if Length(FValues) <> n then Exit;
    if not allow then
    begin
      if up then
      begin
        for k := j - 1 downto AIndex do
          if nv[k] > nv[k + 1] - gap then nv[k] := nv[k + 1] - gap;
      end
      else
        for k := j + 1 to AIndex do
          if nv[k] < nv[k - 1] + gap then nv[k] := nv[k - 1] + gap;
      Break;
    end;
    if up then
    begin
      if w < need then w := need;
      if w > PushRoom(j, True) then w := PushRoom(j, True);
    end
    else
    begin
      if w > need then w := need;
      if w < PushRoom(j, False) then w := PushRoom(j, False);
    end;
    nv[j] := w;
    order[cnt] := j;
    Inc(cnt);
  end;
  old := FValues;
  FValues := nv;
  ValuesChanged;
  moved := False;
  for k := 0 to cnt - 1 do
    if nv[order[k]] <> old[order[k]] then
    begin
      if not moved then Invalidate;
      moved := True;
      DoThumbChange(order[k]);
    end;
  if moved then DoChange;
end;

procedure TTyMultiTrackBarBase.ThumbIndexMoved(AFrom, ATo: Integer);
begin
end;

function TTyMultiTrackBarBase.AddUserThumb(AValue: Integer): Integer;
var
  v: array of Integer;
  n, k, i: Integer;
begin
  n := Length(FValues);
  k := 0;
  while (k < n) and (FValues[k] <= AValue) do Inc(k);
  v := nil;
  SetLength(v, n + 1);
  for i := 0 to k - 1 do v[i] := FValues[i];
  v[k] := AValue;
  for i := k to n - 1 do v[i + 1] := FValues[i];
  { The selected thumb keeps its thumb: one place on when the new one comes before it. }
  if FSelectedThumb >= k then Inc(FSelectedThumb);
  SetThumbValues(v);
  Result := k;
end;

procedure TTyMultiTrackBarBase.RemoveThumb(AIndex: Integer);
var
  v: array of Integer;
  i, sel, newSel: Integer;
begin
  v := nil;
  SetLength(v, Length(FValues) - 1);
  for i := 0 to AIndex - 1 do v[i] := FValues[i];
  for i := AIndex + 1 to High(FValues) do v[i - 1] := FValues[i];
  sel := FSelectedThumb;
  if sel = AIndex then newSel := -1
  else if sel > AIndex then newSel := sel - 1
  else newSel := sel;
  { Held aside while the thumbs shrink, then set once: OnThumbSelect only for a new index. }
  FSelectedThumb := -1;
  SetThumbValues(v);
  FSelectedThumb := sel;
  SelectedThumb := newSel;
end;

procedure TTyMultiTrackBarBase.DoThumbRemoving(AIndex: Integer; var AAllow: Boolean);
begin
  if Assigned(FOnThumbRemoving) then FOnThumbRemoving(Self, AIndex, AAllow);
end;

function TTyMultiTrackBarBase.RemoveDistance: Integer;
var
  ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  { #182: through StyleMetric, so the bar's own StyleOverride can set it. }
  Result := MulDiv(StyleMetric(TyTrackRemoveDistanceVar, TyTrackRemoveDistance), ppi, 96);
end;

procedure TTyMultiTrackBarBase.SetMinThumbs(const AValue: Integer);
begin
  if AValue < 0 then FMinThumbs := 0 else FMinThumbs := AValue;
end;

procedure TTyMultiTrackBarBase.SetMaxThumbs(const AValue: Integer);
begin
  if AValue < 0 then FMaxThumbs := 0 else FMaxThumbs := AValue;
end;

function TTyMultiTrackBarBase.UserAddThumb(AValue: Integer): Integer;
var
  n, k, gap, lo, hi, v: Integer;
begin
  Result := -1;
  n := Length(FValues);
  if (FMaxThumbs > 0) and (n >= FMaxThumbs) then Exit;
  { The gap the new thumb must keep: MinGap itself (none while crossing). }
  if FAllowCrossing then gap := 0 else gap := FMinGap;
  k := 0;
  while (k < n) and (FValues[k] <= AValue) do Inc(k);
  lo := FMin;
  hi := FMax;
  if hi < lo then hi := lo;
  if (k > 0) and (FValues[k - 1] + gap > lo) then lo := FValues[k - 1] + gap;
  if (k < n) and (FValues[k] - gap < hi) then hi := FValues[k] - gap;
  if lo > hi then Exit;
  v := AValue;
  if v < lo then v := lo;
  if v > hi then v := hi;
  Result := AddUserThumb(v);
  if (Result < 0) or (Result >= Length(FValues)) then Result := -1;
end;

function TTyMultiTrackBarBase.DragsAnAddedThumb: Boolean;
begin
  Result := True;
end;

function TTyMultiTrackBarBase.SpanAtPoint(X, Y: Integer): Integer;
begin
  Result := -1;
end;

procedure TTyMultiTrackBarBase.UserMoveSpan(ALow, ADelta: Integer);
var
  n, hi, d: Integer;

  { ADelta held so both ends stay at the neighbours (each +/- the gap) and Min..Max. }
  function Held(ADelta: Integer): Integer;
  var
    lo, top, gap: Integer;
  begin
    gap := EffectiveGap;
    lo := FMin;
    top := FMax;
    if top < lo then top := lo;
    if (ALow > 0) and (FValues[ALow - 1] + gap > lo) then lo := FValues[ALow - 1] + gap;
    if (hi < n - 1) and (FValues[hi + 1] - gap < top) then top := FValues[hi + 1] - gap;
    Result := ADelta;
    if FValues[hi] + Result > top then Result := top - FValues[hi];
    if FValues[ALow] + Result < lo then Result := lo - FValues[ALow];
    { A span wider than the room it is in (only from code) does not move at all. }
    if (FValues[ALow] + Result < lo) or (FValues[hi] + Result > top) then Result := 0;
  end;

  { Ask end AIndex about going by d; False = refused or the thumbs changed under it. }
  function Asked(AIndex: Integer): Boolean;
  var
    v: Integer;
    allow: Boolean;
  begin
    v := FValues[AIndex] + d;
    allow := True;
    DoThumbChanging(AIndex, v, allow);
    Result := allow and (Length(FValues) = n);
    if Result then d := Held(v - FValues[AIndex]);
  end;

begin
  n := Length(FValues);
  hi := ALow + 1;
  if (ALow < 0) or (hi >= n) then Exit;
  d := Held(ADelta);
  if d = 0 then Exit;
  if not Asked(ALow) or (d = 0) then Exit;
  if not Asked(hi) or (d = 0) then Exit;
  Inc(FValues[ALow], d);
  Inc(FValues[hi], d);
  ValuesChanged;
  Invalidate;
  DoThumbChange(ALow);
  DoThumbChange(hi);
  DoChange;
end;

function TTyMultiTrackBarBase.DrawnRemoving(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex = GetRemovingThumb);
end;

function TTyMultiTrackBarBase.SegmentDrawnRemoving(AIndex: Integer): Boolean;
begin
  Result := False;
end;

function TTyMultiTrackBarBase.CanRemoveThumb: Boolean;
begin
  Result := FAllowUserThumbs and (Length(FValues) > FMinThumbs);
end;

function TTyMultiTrackBarBase.UserRemoveThumb(AIndex: Integer): Boolean;
var
  allow: Boolean;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= Length(FValues)) or not CanRemoveThumb then Exit;
  allow := True;
  DoThumbRemoving(AIndex, allow);
  if not allow then Exit;
  { The handler may have changed the thumbs: the index, or the room above MinThumbs, gone. }
  if (AIndex >= Length(FValues)) or not CanRemoveThumb then Exit;
  FDragThumb := -1;
  FDragSpan := -1;
  FHoverThumb := -1;
  RemoveThumb(AIndex);
  Invalidate;
  Result := True;
end;

function TTyMultiTrackBarBase.DraggedOff(X, Y: Integer): Boolean;
var
  c, len, d: Integer;
begin
  Result := False;
  if not CanRemoveThumb then Exit;
  { Across the track: Y on a horizontal bar, X on a vertical one; measured from the edge of
    the control, so anywhere in it is on the track. }
  if FOrientation = toVertical then
  begin
    c := X;
    len := ClientWidth;
  end
  else
  begin
    c := Y;
    len := ClientHeight;
  end;
  if c < 0 then d := -c
  else if c >= len then d := c - (len - 1)
  else d := 0;
  Result := d > RemoveDistance;
end;

function TTyMultiTrackBarBase.StartSpanDrag(X, Y, APos: Integer): Boolean;
var
  s: Integer;
begin
  Result := False;
  if not FDraggableRanges then Exit;
  s := SpanAtPoint(X, Y);
  if (s < 0) or (s + 1 >= Length(FValues)) or not ThumbEnabled(s) or not ThumbEnabled(s + 1) then
    Exit;
  FDragSpan := s;
  FGrab := APos - ThumbCentre(s);
  FHoverThumb := -1;
  FRemoving := False;
  SelectedThumb := s;
  Invalidate;
  Result := True;
end;

function TTyMultiTrackBarBase.GetRemovingThumb: Integer;
begin
  if FRemoving and (FDragThumb >= 0) and (FDragThumb < Length(FValues)) then
    Result := FDragThumb
  else
    Result := -1;
end;

procedure TTyMultiTrackBarBase.SetAllowCrossing(const AValue: Boolean);
begin
  if FAllowCrossing = AValue then Exit;
  FAllowCrossing := AValue;
  if csLoading in ComponentState then Exit;
  { Off again: MinGap holds again, as when it is set. }
  Normalize(True);
  Invalidate;
end;

procedure TTyMultiTrackBarBase.ValuesChanged;
begin
end;

function TTyMultiTrackBarBase.HoldThumbValue(AIndex, AValue: Integer): Boolean;
begin
  Result := False;
end;

procedure TTyMultiTrackBarBase.DoThumbChange(AIndex: Integer);
begin
  if Assigned(FOnThumbChange) then FOnThumbChange(Self, AIndex);
end;

procedure TTyMultiTrackBarBase.DoThumbSelect(AIndex: Integer);
begin
  if Assigned(FOnThumbSelect) then FOnThumbSelect(Self, AIndex);
end;

procedure TTyMultiTrackBarBase.DoChange;
begin
  Inc(FChangeCount);
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyMultiTrackBarBase.EndPress;
var
  c: Integer;
begin
  c := FPressChanges;
  FPressChanges := -1;
  { #182: as LCL's TTrackBar, OnEditingDone after a user change -- here once the press that
    made it (a drag, a jump, an add, a removal) is over, not at every step of a drag. }
  if (c >= 0) and (c <> FChangeCount) then EditingDone;
end;

procedure TTyMultiTrackBarBase.SetMin(const AValue: Integer);
begin
  if FMin = AValue then Exit;
  FMin := AValue;
  if csLoading in ComponentState then Exit;
  Normalize(True);
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetMax(const AValue: Integer);
begin
  if FMax = AValue then Exit;
  FMax := AValue;
  if csLoading in ComponentState then Exit;
  Normalize(True);
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetMinGap(const AValue: Integer);
var
  g: Integer;
begin
  if AValue < 0 then g := 0 else g := AValue;
  if FMinGap = g then Exit;
  FMinGap := g;
  if csLoading in ComponentState then Exit;
  Normalize(True);
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetSelectedThumb(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= Length(FValues)) then AValue := -1;
  { #182: a disabled thumb cannot be selected (from code either). }
  if (AValue >= 0) and not (csLoading in ComponentState) and not ThumbEnabled(AValue) then
    AValue := -1;
  if FSelectedThumb = AValue then Exit;
  FSelectedThumb := AValue;
  Invalidate;
  if not (csLoading in ComponentState) then DoThumbSelect(AValue);
end;

procedure TTyMultiTrackBarBase.SetOrientation(const AValue: TTyTrackOrientation);
var
  w, h: Integer;
begin
  if FOrientation = AValue then Exit;
  FOrientation := AValue;
  { Swap the axis with the orientation, as TTyTrackBar (and LCL) do; not while reading a form,
    whose explicit bounds must win. }
  if not (csLoading in ComponentState) then
  begin
    w := Width; h := Height;
    if ((AValue = toVertical) and (w > h)) or ((AValue = toHorizontal) and (h > w)) then
      SetBounds(Left, Top, h, w);
  end;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetReversed(const AValue: Boolean);
begin
  if FReversed = AValue then Exit;
  FReversed := AValue;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetTickMarks(const AValue: TTyTrackTickMark);
begin
  if FTickMarks = AValue then Exit;
  FTickMarks := AValue;
  PreferredSizeChanged;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetTickStyle(const AValue: TTyTrackTickStyle);
begin
  if FTickStyle = AValue then Exit;
  FTickStyle := AValue;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetFrequency(const AValue: Integer);
var
  f: Integer;
begin
  if AValue < 0 then f := 0 else f := AValue;
  if FFrequency = f then Exit;
  FFrequency := f;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetTickLabels(const AValue: Boolean);
begin
  if FTickLabels = AValue then Exit;
  FTickLabels := AValue;
  if not FTickLabels then FTickLabelPx := 0;
  PreferredSizeChanged;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetOnFormatTickLabel(const AValue: TTyTrackTickLabelEvent);
begin
  FOnFormatTickLabel := AValue;
  if FTickLabels then Invalidate;
end;

procedure TTyMultiTrackBarBase.SetTick(AValue: Integer);
var
  i: Integer;
begin
  if (AValue < FMin) or (AValue > FMax) then Exit;
  for i := 0 to High(FManualTicks) do
    if FManualTicks[i] = AValue then Exit;
  SetLength(FManualTicks, Length(FManualTicks) + 1);
  FManualTicks[High(FManualTicks)] := AValue;
  if FTickStyle = ttsManual then Invalidate;
end;

procedure TTyMultiTrackBarBase.ClearTicks;
begin
  if Length(FManualTicks) = 0 then Exit;
  SetLength(FManualTicks, 0);
  if FTickStyle = ttsManual then Invalidate;
end;

function TTyMultiTrackBarBase.TickCount: Integer;
begin
  Result := Length(FManualTicks);
end;

procedure TTyMultiTrackBarBase.Loaded;
begin
  inherited Loaded;
  { The values arrive in whatever order the form file lists them, possibly before Min and Max:
    settle them now, silently -- reading a form is not the user moving a thumb. }
  Normalize(False);
  if FSelectedThumb >= Length(FValues) then FSelectedThumb := -1;
  Invalidate;
end;

function TTyMultiTrackBarBase.ThumbEnabled(AIndex: Integer): Boolean;
begin
  Result := True;
end;

procedure TTyMultiTrackBarBase.PreferredSizeChanged;
begin
  InvalidatePreferredSize;
  AdjustSize;
end;

procedure TTyMultiTrackBarBase.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;
  PreferredSizeChanged;
end;

function TTyMultiTrackBarBase.ThumbColor(AIndex: Integer): TColor;
begin
  Result := clDefault;
end;

function TTyMultiTrackBarBase.ThumbStyleClass(AIndex: Integer): string;
begin
  Result := '';
end;

function TTyMultiTrackBarBase.ThumbHint(AIndex: Integer): string;
begin
  Result := '';
end;

function TTyMultiTrackBarBase.SegmentStyle(AIndex: Integer; out ATypeKey,
  AStyleClass: string): Boolean;
begin
  ATypeKey := '';
  AStyleClass := '';
  Result := False;
end;

function TTyMultiTrackBarBase.Inverted: Boolean;
begin
  Result := (FOrientation = toVertical) xor FReversed;
end;

function TTyMultiTrackBarBase.FrameInsets(APPI: Integer): TRect;
begin
  Result := TyTrackFrameInsets(CurrentStyle, StyleInState(CurrentStates + [tysFocused]), APPI);
end;

function TTyMultiTrackBarBase.ContentRectIn(const AClient: TRect; APPI: Integer): TRect;
begin
  Result := TyTrackContentRect(AClient, FrameInsets(APPI));
end;

function TTyMultiTrackBarBase.MainOrigin: Integer;
var
  C: TRect;
begin
  C := ContentRectIn(Rect(0, 0, ClientWidth, ClientHeight), Font.PixelsPerInch);
  if FOrientation = toVertical then Result := C.Top else Result := C.Left;
end;

function TTyMultiTrackBarBase.ThumbLenAt(APPI: Integer): Integer;
begin
  Result := MulDiv(StyleMetric('--track-thumb-length', TyTrackThumbLength), APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyMultiTrackBarBase.MainLen: Integer;
var
  C: TRect;
begin
  C := ContentRectIn(Rect(0, 0, ClientWidth, ClientHeight), Font.PixelsPerInch);
  if FOrientation = toVertical then Result := C.Bottom - C.Top
  else Result := C.Right - C.Left;
  Dec(Result, FValueAreaPx);
  if Result < 1 then Result := 1;
end;

function TTyMultiTrackBarBase.ValueText: string;
begin
  if (FSelectedThumb >= 0) and (FSelectedThumb < Length(FValues)) then
    Result := IntToStr(FValues[FSelectedThumb])
  else if Length(FValues) > 0 then
    Result := IntToStr(FValues[0])
  else
    Result := '';
end;

procedure TTyMultiTrackBarBase.SetShowValue(const AValue: Boolean);
begin
  if FShowValue = AValue then Exit;
  FShowValue := AValue;
  if not FShowValue then
  begin
    FValueAreaPx := 0;
    FValueTextPx := 0;
  end;
  PreferredSizeChanged;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetOnDrawTrack(const AValue: TTyTrackDrawEvent);
begin
  FOnDrawTrack := AValue;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetOnDrawThumb(const AValue: TTyTrackDrawThumbEvent);
begin
  FOnDrawThumb := AValue;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.SetOnDrawSegment(const AValue: TTyTrackDrawSegmentEvent);
begin
  FOnDrawSegment := AValue;
  Invalidate;
end;

function TTyMultiTrackBarBase.ThumbOffset(AIndex: Integer): Integer;
begin
  CheckIndex(AIndex);
  Result := MainOrigin + TyTrackThumbOffset(MainLen, ThumbLenAt(Font.PixelsPerInch), FMin,
    FMax, FValues[AIndex], Inverted);
end;

function TTyMultiTrackBarBase.ThumbCentre(AIndex: Integer): Integer;
begin
  Result := ThumbOffset(AIndex) + ThumbLenAt(Font.PixelsPerInch) div 2;
end;

function TTyMultiTrackBarBase.ThumbRect(AIndex: Integer): TRect;
var
  TW, Off: Integer;
begin
  TW := ThumbLenAt(Font.PixelsPerInch);
  Off := ThumbOffset(AIndex);
  if FOrientation = toVertical then
    Result := Rect(0, Off, ClientWidth, Off + TW)
  else
    Result := Rect(Off, 0, Off + TW, ClientHeight);
end;

procedure TTyMultiTrackBarBase.SpanOnTrack(AIndex, AThumbLen, AMainLen: Integer;
  out ALow, AHigh: Integer);
var
  a, b, n: Integer;
begin
  n := Length(FValues);
  { Each end is a thumb's centre; segment 0 starts and segment n ends at the groove's end on
    the Min / Max side, whichever end of the control that is. }
  if AIndex = 0 then
  begin
    if Inverted then a := AMainLen else a := 0;
  end
  else
    a := TyTrackThumbOffset(AMainLen, AThumbLen, FMin, FMax, FValues[AIndex - 1], Inverted)
      + AThumbLen div 2;
  if AIndex = n then
  begin
    if Inverted then b := 0 else b := AMainLen;
  end
  else
    b := TyTrackThumbOffset(AMainLen, AThumbLen, FMin, FMax, FValues[AIndex], Inverted)
      + AThumbLen div 2;
  if a <= b then begin ALow := a; AHigh := b; end
  else begin ALow := b; AHigh := a; end;
end;

function TTyMultiTrackBarBase.SegmentSpan(AIndex, APPI: Integer; out ALow,
  AHigh: Integer): Boolean;
var
  org: Integer;
begin
  ALow := 0;
  AHigh := 0;
  Result := (AIndex >= 0) and (AIndex <= Length(FValues));
  if not Result then Exit;
  SpanOnTrack(AIndex, ThumbLenAt(APPI), MainLen, ALow, AHigh);
  { Client px, as the declaration says: the track starts inside the frame (#236). }
  org := MainOrigin;
  Inc(ALow, org);
  Inc(AHigh, org);
end;

procedure TTyMultiTrackBarBase.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  ppi, thumbW, cross: Integer;
  ins: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  { TTyTrackBar's sum, term by term: thumb, tick, readout, label strip(s), frame.
    #237: a thumb given a thickness asks for that, one that was not for the default
    thumb's length across. #236: the frame is the padding AND the focus ring, on the
    two edges across the track. }
  thumbW := MulDiv(StyleMetric('--track-thumb-thickness', 0), ppi, 96);
  if thumbW < 1 then thumbW := MulDiv(TyTrackThumbLength, ppi, 96);
  cross := thumbW + MulDiv(4, ppi, 96);
  if FShowValue and (FValueTextPx > 0) then Inc(cross, FValueTextPx);
  if FTickLabels and (FTickLabelPx > 0) then
    if FTickMarks = ttmBoth then Inc(cross, 2 * FTickLabelPx)
    else Inc(cross, FTickLabelPx);
  ins := FrameInsets(ppi);
  if FOrientation = toVertical then Inc(cross, ins.Left + ins.Right)
  else Inc(cross, ins.Top + ins.Bottom);
  if cross < 1 then cross := 1;
  if FOrientation = toVertical then
  begin
    PreferredWidth := cross;
    PreferredHeight := 0;
  end
  else
  begin
    PreferredWidth := 0;
    PreferredHeight := cross;
  end;
end;

{ AStyle's colours with their alpha multiplied by AOpacity: a thumb drawn removing fades by
  its own opacity, which the painter only applies to a whole paint. Image fills are left as
  they are. }
procedure FadeThumbStyle(var AStyle: TTyStyleSet; AOpacity: Single);

  function Fade(c: TTyColor): TTyColor;
  begin
    Result := TyRGBA(TyRedOf(c), TyGreenOf(c), TyBlueOf(c), Round(TyAlphaOf(c) * AOpacity));
  end;

var
  i: Integer;
begin
  if AOpacity < 0 then AOpacity := 0;
  if AOpacity > 1 then AOpacity := 1;
  with AStyle.Background do
  begin
    Color := Fade(Color);
    GradFrom := Fade(GradFrom);
    GradTo := Fade(GradTo);
    { The stops are shared with the theme's resolved (cached) style: faded in a copy. }
    GradStops := Copy(GradStops);
    for i := 0 to High(GradStops) do GradStops[i].Color := Fade(GradStops[i].Color);
  end;
  AStyle.BorderColor := Fade(AStyle.BorderColor);
  AStyle.OutlineColor := Fade(AStyle.OutlineColor);
end;

procedure TTyMultiTrackBarBase.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, St, Rm: TTyStyleSet;
  R, CR, SlideR, GrooveR, SegR, ThumbR: TRect;
  Ticks: TTyTrackTicks;
  TW, MLen, Off, i, n, lo, hi, topIdx, ThumbTh, ThumbRad: Integer;
  key, cls: string;
  c: TColor;
  vs, vw: TSize;
  dflt, segDflt: Boolean;
  oldLabelPx, oldTextPx: Integer;

  procedure DrawThumb(AIndex: Integer);
  var
    States: TTyStateSet;
    removing: Boolean;
    thumbCls: string;
  begin
    Off := TyTrackThumbOffset(MLen, TW, FMin, FMax, FValues[AIndex], Inverted);
    if FOrientation = toVertical then
      ThumbR := Rect(SlideR.Left, SlideR.Top + Off, SlideR.Right, SlideR.Top + Off + TW)
    else
      ThumbR := Rect(SlideR.Left + Off, SlideR.Top, SlideR.Left + Off + TW, SlideR.Bottom);
    { #237: a thickness across the track, when the bar's tokens give one. }
    TyTrackFitThumbAcross(SlideR, FOrientation, ThumbTh, ThumbR);
    States := [];
    if AIndex = FDragThumb then Include(States, tysActive)
    else if AIndex = FHoverThumb then Include(States, tysHover)
    else Include(States, tysNormal);
    { The thumb the keyboard drives, while the control has the focus: a theme can mark it. }
    if Focused and (AIndex = FSelectedThumb) then Include(States, tysFocused);
    { Dragged off far enough to go on release: its own class and the removing one. }
    removing := DrawnRemoving(AIndex);
    thumbCls := ThumbStyleClass(AIndex);
    if removing then thumbCls := Trim(thumbCls + ' ' + TyTrackRemovingClass);
    St := ActiveController.Model.ResolveStyle('TyTrackThumb', thumbCls, States);
    if ThumbRad >= 0 then St.BorderRadius := ThumbRad;   // #237
    c := ThumbColor(AIndex);
    if c <> clDefault then
    begin
      c := ColorToRGB(c);
      St.Background := Default(TTyFill);
      St.Background.Kind := tfkSolid;
      St.Background.Color := TyRGB(Red(c), Green(c), Blue(c));
      Include(St.Present, tpBackground);
    end;
    if removing and (tpOpacity in St.Present) then FadeThumbStyle(St, St.Opacity);
    { #242: the style is resolved first, so OnDrawThumb and a descendant's PaintThumb get
      the thumb as the bar would paint it. }
    PaintThumb(P, AIndex, ThumbR, St, States);
  end;

begin
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    DrawFrame(P, R, S);
    oldLabelPx := FTickLabelPx;
    oldTextPx := FValueTextPx;

    { #236. Everything below is laid out in CR, the client rectangle less what the frame
      keeps -- the focus ring and the style's padding -- as TTyTrackBar lays its parts out.
      #237: the thumbs' length, thickness and corners from this bar's tokens. }
    CR := ContentRectIn(R, APPI);
    TW := ThumbLenAt(APPI);
    ThumbTh := P.Scale(StyleMetric('--track-thumb-thickness', 0));
    ThumbRad := StyleMetric('--track-thumb-radius', -1);
    { The readout strip, measured as TTyTrackBar measures it: as wide as the wider of Min and
      Max, so the track keeps its length whatever the value. }
    if FShowValue then
    begin
      vs := P.MeasureText(IntToStr(FMin), S.FontName, ResolveFontSize(S), S.FontWeight);
      vw := P.MeasureText(IntToStr(FMax), S.FontName, ResolveFontSize(S), S.FontWeight);
      if vs.cx > vw.cx then vw := vs;
      FValueTextPx := vw.cy;
      if FOrientation = toVertical then
        FValueAreaPx := vw.cy + MulDiv(4, APPI, 96)
      else
        FValueAreaPx := vw.cx + MulDiv(8, APPI, 96);
    end
    else
    begin
      FValueAreaPx := 0;
      FValueTextPx := 0;
    end;
    if FOrientation = toVertical then MLen := (CR.Bottom - CR.Top) - FValueAreaPx
    else MLen := (CR.Right - CR.Left) - FValueAreaPx;
    if MLen < 1 then MLen := 1;

    { The tick band: the same inputs TTyTrackBar hands the shared layout. }
    Ticks := Default(TTyTrackTicks);
    Ticks.Orientation := FOrientation;
    Ticks.TickMarks := FTickMarks;
    Ticks.TickStyle := FTickStyle;
    Ticks.Frequency := FFrequency;
    Ticks.Manual := FManualTicks;
    Ticks.Min := FMin;
    Ticks.Max := FMax;
    Ticks.Invert := Inverted;
    Ticks.MainLen := MLen;
    Ticks.ThumbLen := TW;
    Ticks.Labels := FTickLabels;
    Ticks.FontName := S.FontName;
    Ticks.FontSize := ResolveFontSize(S);
    Ticks.FontWeight := S.FontWeight;
    Ticks.Color := S.TextColor;
    Ticks.Sender := Self;
    Ticks.OnFormatLabel := FOnFormatTickLabel;
    TyLayoutTrackTicks(P, Ticks);
    FTickLabelPx := Ticks.LabelBand;
    SlideR := TyTrackSlideRect(CR, FOrientation, FTickMarks, Ticks.TickBand + Ticks.LabelBand,
      FValueAreaPx);

    { TyTrackGrooveThickness's --track-thickness, read through StyleMetric (#182) so the bar's
      own StyleOverride can set it. }
    GrooveR := TyTrackGrooveRect(SlideR, FOrientation, MLen,
      P.Scale(StyleMetric('--track-thickness', TyTrackThickness)));
    { The track -- the groove and the fills on it -- unless the owner draws it. }
    dflt := True;
    if Assigned(FOnDrawTrack) then FOnDrawTrack(Self, P, GrooveR, dflt);
    if dflt then PaintGroove(P, GrooveR, MLen, APPI);

    { The segments, groove-thick, centre to centre: each offered to OnDrawSegment, then filled
      when the final class names a style for it. None of it when the owner drew the track. }
    n := Length(FValues);
    for i := 0 to n do
    begin
      if not dflt then Break;
      SpanOnTrack(i, TW, MLen, lo, hi);
      if FOrientation = toVertical then
        SegR := Rect(GrooveR.Left, SlideR.Top + lo, GrooveR.Right, SlideR.Top + hi)
      else
        SegR := Rect(SlideR.Left + lo, GrooveR.Top, SlideR.Left + hi, GrooveR.Bottom);
      segDflt := True;
      if Assigned(FOnDrawSegment) then FOnDrawSegment(Self, P, i, SegR, segDflt);
      if not segDflt then Continue;
      if not SegmentStyle(i, key, cls) or (key = '') then Continue;
      if hi <= lo then Continue;
      St := ActiveController.Model.ResolveStyle(key, cls, []);
      if not (tpBackground in St.Present) then Continue;
      if SegmentDrawnRemoving(i) then
      begin
        { The span goes with its thumbs: faded as they are. }
        Rm := ActiveController.Model.ResolveStyle('TyTrackThumb', TyTrackRemovingClass, []);
        if tpOpacity in Rm.Present then FadeThumbStyle(St, Rm.Opacity);
      end;
      P.FillBackground(SegR, St.Background, St.BorderRadius);
    end;

    { The thumbs in order, the one being dragged (else the selected one) last so it stays on
      top where two overlap. }
    topIdx := FDragThumb;
    if (topIdx < 0) or (topIdx >= n) then topIdx := FSelectedThumb;
    if topIdx >= n then topIdx := -1;
    for i := 0 to n - 1 do
      if i <> topIdx then DrawThumb(i);
    if topIdx >= 0 then DrawThumb(topIdx);

    TyDrawTrackTicks(P, CR, Ticks);

    { The readout, in the strip the track gave up; as TTyTrackBar's, ink and font from the
      bar's own style. }
    if FShowValue and (FValueAreaPx > 0) then
    begin
      if FOrientation = toVertical then
        P.DrawText(Rect(CR.Left, CR.Bottom - FValueAreaPx, CR.Right, CR.Bottom),
          ValueText, S.FontName, ResolveFontSize(S), S.FontWeight, S.TextColor,
          taCenter, tlCenter, False)
      else
        { #236: two px after the number, as TTyTrackBar draws it -- one thumb with the readout
          is the same picture on both. }
        P.DrawText(Rect(CR.Right - FValueAreaPx, CR.Top, CR.Right - P.Scale(2), CR.Bottom),
          ValueText, S.FontName, ResolveFontSize(S), S.FontWeight, S.TextColor,
          taRightJustify, tlCenter, False);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
  { #182: the label strip and the readout are measured here: a new size is a new answer. }
  if (FTickLabelPx <> oldLabelPx) or (FValueTextPx <> oldTextPx) then PreferredSizeChanged;
end;

procedure TTyMultiTrackBarBase.PaintGroove(APainter: TTyPainter; const AGroove: TRect;
  AMainLen, APPI: Integer);
var
  St: TTyStyleSet;
begin
  St := ActiveController.Model.ResolveStyle('TyTrackGroove', '', []);
  TyFillSubElement(APainter, AGroove, St, TyUniformCorners(St.BorderRadius));
end;

procedure TTyMultiTrackBarBase.PaintThumb(APainter: TTyPainter; AIndex: Integer;
  const ARect: TRect; const AStyle: TTyStyleSet; AStates: TTyStateSet);
var
  dflt: Boolean;
begin
  dflt := True;
  if Assigned(FOnDrawThumb) then
    FOnDrawThumb(Self, APainter, AIndex, ARect, AStyle, AStates, dflt);
  if dflt then TyDrawTrackThumb(APainter, ARect, AStyle);
end;

procedure TTyMultiTrackBarBase.SetLineSize(const AValue: Integer);
begin
  if AValue < 1 then FLineSize := 1 else FLineSize := AValue;
end;

procedure TTyMultiTrackBarBase.SetPageSize(const AValue: Integer);
begin
  if AValue < 1 then FPageSize := 1 else FPageSize := AValue;
end;

function TTyMultiTrackBarBase.ThumbAtPoint(X, Y: Integer): Integer;
var
  i, pos, d, best: Integer;
  r: TRect;
begin
  Result := -1;
  best := High(Integer);
  if FOrientation = toVertical then pos := Y else pos := X;
  for i := 0 to High(FValues) do
  begin
    r := ThumbRect(i);
    if (X < r.Left) or (X >= r.Right) or (Y < r.Top) or (Y >= r.Bottom) then Continue;
    d := Abs(pos - ThumbCentre(i));
    if d < best then
    begin
      best := d;
      Result := i;
    end;
  end;
end;

function TTyMultiTrackBarBase.ValueAt(APos: Integer): Integer;
var
  TW: Integer;
begin
  TW := ThumbLenAt(Font.PixelsPerInch);
  { #236: APos is client px, the track starts at MainOrigin. }
  Result := TyTrackPosFromOffset(MainLen, TW, FMin, FMax, (APos - MainOrigin) - TW div 2,
    Inverted);
end;

function TTyMultiTrackBarBase.ValueAtPoint(X, Y: Integer): Integer;
begin
  if FOrientation = toVertical then Result := ValueAt(Y)
  else Result := ValueAt(X);
end;

function TTyMultiTrackBarBase.NearestEnabledThumb(AValue: Integer): Integer;
var
  i: Integer;
  d, best: Int64;
begin
  Result := -1;
  best := High(Int64);
  { Ascending values, a strict "<": on a tie the lower value -- met first -- keeps it. }
  for i := 0 to High(FValues) do
  begin
    if not ThumbEnabled(i) then Continue;
    d := Abs(Int64(FValues[i]) - AValue);
    if d < best then
    begin
      best := d;
      Result := i;
    end;
  end;
end;

function TTyMultiTrackBarBase.NextEnabledThumb(AFrom: Integer; AForward: Boolean): Integer;
var
  j: Integer;
begin
  Result := -1;
  if AFrom < -1 then Exit;
  j := AFrom;
  repeat
    if AForward then Inc(j) else Dec(j);
    if (j < 0) or (j > High(FValues)) then Exit;
  until ThumbEnabled(j);
  Result := j;
end;

function TTyMultiTrackBarBase.TabThumb(AForward: Boolean): Integer;
begin
  if (FSelectedThumb >= 0) and (FSelectedThumb < Length(FValues))
     and ThumbEnabled(FSelectedThumb) then
    Result := NextEnabledThumb(FSelectedThumb, AForward)
  else if AForward then
    Result := NextEnabledThumb(-1, True)
  else
    Result := NextEnabledThumb(Length(FValues), False);
end;

function TTyMultiTrackBarBase.KeyThumb: Integer;
var
  i: Integer;
begin
  if (FSelectedThumb >= 0) and (FSelectedThumb < Length(FValues))
    and ThumbEnabled(FSelectedThumb) then
    Exit(FSelectedThumb);
  for i := 0 to High(FValues) do
    if ThumbEnabled(i) then Exit(i);
  Result := -1;
end;

function TTyMultiTrackBarBase.KeyShiftState: TShiftState;
begin
  Result := GetKeyShiftState;
  if GetKeyState(VK_LBUTTON) < 0 then Include(Result, ssLeft);
  if GetKeyState(VK_RBUTTON) < 0 then Include(Result, ssRight);
  if GetKeyState(VK_MBUTTON) < 0 then Include(Result, ssMiddle);
end;

function TTyMultiTrackBarBase.TabHeld: Boolean;
begin
  Result := GetKeyState(VK_TAB) < 0;
end;

procedure TTyMultiTrackBarBase.DoEnter;
var
  sh: TShiftState;
  i: Integer;
begin
  sh := KeyShiftState;
  { #182: given from code with a thumb selected, the focus keeps it: only Tab and Shift+Tab
    start at the near end. }
  if (sh * [ssLeft, ssRight, ssMiddle] = [])
     and (TabHeld or (FSelectedThumb < 0) or (FSelectedThumb > High(FValues))
       or not ThumbEnabled(FSelectedThumb)) then
  begin
    { The near end for the direction the focus came from: the last enabled thumb for
      Shift+Tab, else the first. }
    if ssShift in sh then
    begin
      i := High(FValues);
      while (i >= 0) and not ThumbEnabled(i) do Dec(i);
    end
    else
    begin
      i := 0;
      while (i <= High(FValues)) and not ThumbEnabled(i) do Inc(i);
      if i > High(FValues) then i := -1;
    end;
    if i >= 0 then SelectedThumb := i;
  end;
  inherited DoEnter;
end;

function TTyMultiTrackBarBase.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  i, c: Integer;
  v: Int64;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if Result or not IsEnabled then Exit;
  i := KeyThumb;
  if i < 0 then Exit;
  v := FValues[i];
  { #182: on a Reversed bar the other way in value, the same way on screen (TyTrackInputStep). }
  if WheelDelta > 0 then Inc(v, TyTrackInputStep(FLineSize, FReversed))
  else if WheelDelta < 0 then Inc(v, TyTrackInputStep(-FLineSize, FReversed));
  if v > High(Integer) then v := High(Integer);
  if v < Low(Integer) then v := Low(Integer);
  SelectedThumb := i;
  c := FChangeCount;
  UserMoveThumb(i, v);
  if FChangeCount <> c then EditingDone;   // #182, as a key
  Result := True;
end;

procedure TTyMultiTrackBarBase.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  PressAt(Button, Shift, X, Y);
  { #425: not on the further presses of a multi-click, and gone if it was up: the second press
    of a double-click on a gradient stop opens a modal colour dialog (TTyGradientTrackBar's
    MouseDown, after this one), which the topmost tip would stand over. A drag that follows
    shows it on its first step. }
  if Shift * [ssDouble, ssTriple, ssQuad] <> [] then
    HidePositionTip
  else
    UpdatePositionTip;
end;

procedure TTyMultiTrackBarBase.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  DragAt(Shift, X, Y);
  UpdatePositionTip;
end;

function TTyMultiTrackBarBase.PositionToolTipText(AValue: Integer): string;
begin
  Result := TyTrackTipText(FPositionToolTipFormat, AValue);
  if Assigned(FOnFormatPositionToolTip) then FOnFormatPositionToolTip(Self, AValue, Result);
end;

procedure TTyMultiTrackBarBase.UpdatePositionTip;
begin
  if (FPositionToolTip <> tptNone) and (FDragThumb >= 0) and (FDragThumb < Length(FValues))
     and (FDragSpan < 0) and not FRemoving then
    ShowPositionTip(PositionToolTipText(FValues[FDragThumb]), ThumbRect(FDragThumb))
  else
    HidePositionTip;
end;

procedure TTyMultiTrackBarBase.ShowPositionTip(const AText: string; const AThumb: TRect);
begin
  TyShowTrackTip(Self, FTipWnd, AText, AThumb, FPositionToolTip,
    MulDiv(StyleMetric('--track-tip-gap', TyTrackTipGapDefault), Font.PixelsPerInch, 96));
end;

procedure TTyMultiTrackBarBase.HidePositionTip;
begin
  TyHideTrackTip(FTipWnd);
end;

procedure TTyMultiTrackBarBase.PressAt(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  idx, pos: Integer;
  onThumb, handled: Boolean;
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  FDragSpan := -1;
  FCaptureLost := False;
  FPressChanges := FChangeCount;
  { The further presses of a multi-click whose first press OnTrackClick took: the same click. }
  if Shift * [ssDouble, ssTriple, ssQuad] = [] then FTrackClickTaken := False
  else if FTrackClickTaken then Exit;
  if FOrientation = toVertical then pos := Y else pos := X;
  idx := ThumbAtPoint(X, Y);
  { A disabled thumb is inert: pressing it neither moves it nor picks another thumb. }
  if (idx >= 0) and not ThumbEnabled(idx) then Exit;
  { Off every thumb, on a first press: the application has the first say. }
  if (idx < 0) and Assigned(FOnTrackClick) and (Shift * [ssDouble, ssTriple, ssQuad] = []) then
  begin
    handled := False;
    FOnTrackClick(Self, ValueAtPoint(X, Y), handled);
    if handled then
    begin
      FTrackClickTaken := True;
      FHoverThumb := -1;
      Invalidate;
      Exit;
    end;
    { The handler may have added, removed or moved thumbs (or disabled the bar): any index
      from before it is stale, so look again at what is under the pointer. }
    if not IsEnabled then Exit;
    idx := ThumbAtPoint(X, Y);
    if (idx >= 0) and not ThumbEnabled(idx) then Exit;
  end;
  onThumb := idx >= 0;
  { On a span DraggableRanges drags: the press takes the whole span. }
  if not onThumb and StartSpanDrag(X, Y, pos) then Exit;
  if not onThumb and FAllowUserThumbs then
  begin
    { The bare track adds a thumb there, and the press drags it on; past MaxThumbs, or
      where there is no room, the press does nothing. (A further press of a multi-click
      lands on the thumb the first one added, or meets the same MaxThumbs / no room.) }
    idx := UserAddThumb(ValueAt(pos));
    if idx < 0 then Exit;
    FHoverThumb := -1;
    FRemoving := False;
    { A range bar's new range is centred on the press: the press drags it whole when
      DraggableRanges is on, and only selects it otherwise. }
    if not DragsAnAddedThumb then
    begin
      SelectedThumb := idx;
      StartSpanDrag(X, Y, pos);
      Invalidate;
      Exit;
    end;
    FGrab := pos - ThumbCentre(idx);
    FDragThumb := idx;
    SelectedThumb := idx;
    Invalidate;
    Exit;
  end;
  if onThumb then
    { Grabbed where it was pressed: a press that does not move does not move the thumb. }
    FGrab := pos - ThumbCentre(idx)
  else
  begin
    { On the groove: the nearest enabled thumb comes to the pointer. }
    idx := NearestEnabledThumb(ValueAt(pos));
    if idx < 0 then Exit;
    FGrab := 0;
  end;
  FDragThumb := idx;
  FHoverThumb := -1;
  FRemoving := False;
  SelectedThumb := idx;
  if not onThumb then UserMoveThumb(idx, ValueAt(pos));
  Invalidate;
end;

procedure TTyMultiTrackBarBase.DragAt(Shift: TShiftState; X, Y: Integer);
var
  pos, v, i, j, h: Integer;
  off: Boolean;
begin
  if not IsEnabled then Exit;
  inherited MouseMove(Shift, X, Y);
  if ((FDragThumb >= 0) or (FDragSpan >= 0)) and (FCaptureLost or not (ssLeft in Shift)) then
    EndLostDrag;
  if FDragSpan >= 0 then
  begin
    { The lower end follows the pointer as a dragged thumb would, grabbed where pressed; the
      span goes with it. Not removed off the track: only a dragged end is. }
    if FDragSpan + 1 >= Length(FValues) then Exit;
    if FOrientation = toVertical then pos := Y else pos := X;
    UserMoveSpan(FDragSpan, ValueAt(pos - FGrab) - FValues[FDragSpan]);
    Exit;
  end;
  if FDragThumb >= 0 then
  begin
    { Off the track far enough to be removed: drawn so, and it stays where it was meanwhile;
      back within the distance it follows the pointer again. }
    off := DraggedOff(X, Y);
    if off <> FRemoving then
    begin
      FRemoving := off;
      Invalidate;
    end;
    if off then Exit;
    if FOrientation = toVertical then pos := Y else pos := X;
    v := ValueAt(pos - FGrab);
    i := FDragThumb;
    { Thumbs on the same value (MinGap 0) are told apart by the direction of the drag: the one
      that can go that way takes over, or a pile at Min / Max could never be pulled apart.
      Not when they cross: then any of them can go either way, and the one pressed is the one
      that goes. }
    j := i;
    if FAllowCrossing then
      // the thumb pressed stays the thumb dragged
    else if v > FValues[i] then
      while (j < High(FValues)) and (FValues[j + 1] = FValues[i]) and ThumbEnabled(j + 1) do Inc(j)
    else if v < FValues[i] then
      while (j > 0) and (FValues[j - 1] = FValues[i]) and ThumbEnabled(j - 1) do Dec(j);
    if j <> i then
    begin
      FDragThumb := j;
      SelectedThumb := j;
    end;
    { Refused, the thumb stays and FGrab with it: the next step is measured from the same
      grip, so when a later one is allowed the thumb lands under the pointer as grabbed. }
    UserMoveThumb(FDragThumb, v);
    Invalidate;
  end
  else
  begin
    h := ThumbAtPoint(X, Y);
    if (h >= 0) and not ThumbEnabled(h) then h := -1;
    if h <> FHoverThumb then
    begin
      FHoverThumb := h;
      Invalidate;
    end;
  end;
end;

procedure TTyMultiTrackBarBase.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
  off: Boolean;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    { Released off the track: the dragged thumb goes, if OnThumbRemoving lets it. }
    i := FDragThumb;
    off := (i >= 0) and DraggedOff(X, Y);
    FDragThumb := -1;
    FDragSpan := -1;
    FRemoving := False;
    FCaptureLost := False;
    HidePositionTip;   // #425: the drag is over
    Invalidate;
    if off then UserRemoveThumb(i);
    EndPress;
  end;
end;

procedure TTyMultiTrackBarBase.CaptureChanged;
begin
  inherited CaptureChanged;
  if (FDragThumb >= 0) or (FDragSpan >= 0) then FCaptureLost := True;
  { #425: the tip goes at once -- the next move ends the drag, but after Alt+Tab or a modal
    dialog opened from an event there is no next move here, and the topmost tip would stay
    over the other window. TTyTrackBar ends its drag (and its tip) here too. }
  HidePositionTip;
end;

procedure TTyMultiTrackBarBase.EndLostDrag;
begin
  FDragThumb := -1;
  FDragSpan := -1;
  FRemoving := False;
  FCaptureLost := False;
  HidePositionTip;   // #425
  Invalidate;
  EndPress;
end;

procedure TTyMultiTrackBarBase.MouseLeave;
begin
  inherited MouseLeave;
  { A drag goes on until the button is released, as TTyTrackBar's. }
  FHoverThumb := -1;
  Invalidate;
end;

procedure TTyMultiTrackBarBase.KeyDown(var Key: Word; Shift: TShiftState);
var
  i, nxt, c: Integer;
  v: Int64;
  vk: Word;
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  if (Key = VK_TAB) and (Shift - [ssShift] = []) then
  begin
    nxt := TabThumb(not (ssShift in Shift));
    if nxt >= 0 then
    begin
      SelectedThumb := nxt;
      Key := 0;
    end;
    Exit;
  end;
  { Delete removes the selected thumb -- only one that is selected, and enabled. The key is
    the bar's even when OnThumbRemoving or MinThumbs keeps the thumb. }
  if (Key = VK_DELETE) and FAllowUserThumbs and (Shift * [ssShift, ssCtrl, ssAlt, ssMeta] = [])
     and (FSelectedThumb >= 0) and (FSelectedThumb < Length(FValues))
     and ThumbEnabled(FSelectedThumb) then
  begin
    Key := 0;
    c := FChangeCount;
    UserRemoveThumb(FSelectedThumb);
    if FChangeCount <> c then EditingDone;
    Exit;
  end;
  if not (Key in [VK_RIGHT, VK_UP, VK_LEFT, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END]) then
    Exit;
  { #182: the value keys are the bar's even with no thumb to move, as TTyTrackBar's: left to
    the form, an arrow would move the focus to the next control. }
  vk := Key;
  Key := 0;
  i := KeyThumb;
  if i < 0 then Exit;
  { Value keys, as TTyTrackBar's: up / right increase whichever way the bar runs, so on a
    vertical bar "up increases"; Home / End go as far as the neighbours let. #182: on a
    Reversed bar each key moves the thumb the same way on screen, so the other way in value
    (TyTrackInputStep); Home / End go to the end of the screen they go to unreversed. }
  case vk of
    VK_RIGHT, VK_UP: v := Int64(FValues[i]) + TyTrackInputStep(FLineSize, FReversed);
    VK_LEFT, VK_DOWN: v := Int64(FValues[i]) + TyTrackInputStep(-FLineSize, FReversed);
    VK_PRIOR: v := Int64(FValues[i]) + TyTrackInputStep(FPageSize, FReversed);
    VK_NEXT: v := Int64(FValues[i]) + TyTrackInputStep(-FPageSize, FReversed);
    VK_HOME: if TyTrackInputStep(-1, FReversed) < 0 then v := FMin else v := FMax;
  else
    if TyTrackInputStep(1, FReversed) > 0 then v := FMax else v := FMin;   // VK_END
  end;
  if v > High(Integer) then v := High(Integer);
  if v < Low(Integer) then v := Low(Integer);
  SelectedThumb := i;
  c := FChangeCount;
  UserMoveThumb(i, v);
  { #182: as LCL's TTrackBar, OnEditingDone after each change the user makes. }
  if FChangeCount <> c then EditingDone;
end;

procedure TTyMultiTrackBarBase.CMWantSpecialKey(var Message: TLMKey);
var
  sh: TShiftState;
begin
  if (Message.CharCode = VK_TAB) and Enabled then
  begin
    sh := KeyShiftState;
    if (sh * [ssCtrl, ssAlt, ssMeta] = []) and (TabThumb(not (ssShift in sh)) >= 0) then
    begin
      Message.Result := 1;
      Exit;
    end;
  end;
  inherited;
end;

procedure TTyMultiTrackBarBase.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  i, idx, pos, lo, hi, s, e: Integer;
  any: Boolean;
  r: TRect;
begin
  info := PHintInfo(Message.LParam);
  any := False;
  for i := 0 to High(FValues) do
    if ThumbHint(i) <> '' then
    begin
      any := True;
      Break;
    end;
  if (info = nil) or not any then
  begin
    inherited;
    Exit;
  end;
  idx := ThumbAtPoint(info^.CursorPos.X, info^.CursorPos.Y);
  if idx >= 0 then
  begin
    if ThumbHint(idx) <> '' then info^.HintStr := ThumbHint(idx);
    { Leaving the thumb asks again. }
    info^.CursorRect := ThumbRect(idx);
  end
  else
  begin
    { Between two thumbs: the gap, so reaching either thumb asks again. }
    if FOrientation = toVertical then pos := info^.CursorPos.Y else pos := info^.CursorPos.X;
    lo := MainOrigin;          // #236: the track, not the control
    hi := lo + MainLen;
    for i := 0 to High(FValues) do
    begin
      r := ThumbRect(i);
      if FOrientation = toVertical then begin s := r.Top; e := r.Bottom; end
      else begin s := r.Left; e := r.Right; end;
      if (e <= pos) and (e > lo) then lo := e;
      if (s > pos) and (s < hi) then hi := s;
    end;
    if FOrientation = toVertical then info^.CursorRect := Rect(0, lo, ClientWidth, hi)
    else info^.CursorRect := Rect(lo, 0, hi, ClientHeight);
  end;
  inherited;
end;

procedure TTyMultiTrackBarBase.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

{ TTyTrackRange }

constructor TTyTrackRange.Create(ACollection: TCollection);
var
  b: TTyCustomRangeTrackBar;
begin
  { Before inherited: adding the item tells the bar, which reads the new range's values. A
    range added at the end takes the stretch after the last range: from its High (from Min
    for the first range) to Max, so either end can then be set where it is wanted. }
  if (ACollection is TTyTrackRanges)
     and (TTyTrackRanges(ACollection).Owner is TTyCustomRangeTrackBar) then
  begin
    b := TTyCustomRangeTrackBar(TTyTrackRanges(ACollection).Owner);
    if ACollection.Count > 0 then FLow := TTyTrackRanges(ACollection)[ACollection.Count - 1].FHigh
    else FLow := b.Min;
    FHigh := b.Max;
  end;
  inherited Create(ACollection);
end;

function TTyTrackRange.Bar: TTyCustomRangeTrackBar;
begin
  Result := nil;
  if (Collection is TTyTrackRanges) and (TTyTrackRanges(Collection).Owner is TTyCustomRangeTrackBar) then
    Result := TTyCustomRangeTrackBar(TTyTrackRanges(Collection).Owner);
end;

procedure TTyTrackRange.SetLow(AValue: Integer);
var
  b: TTyCustomRangeTrackBar;
begin
  b := Bar;
  if (b = nil) or b.RangesHeldRaw then FLow := AValue
  else b.SetThumbValue(2 * Index, AValue);       // ValuesChanged writes FLow back
end;

procedure TTyTrackRange.SetHigh(AValue: Integer);
var
  b: TTyCustomRangeTrackBar;
begin
  b := Bar;
  if (b = nil) or b.RangesHeldRaw then FHigh := AValue
  else b.SetThumbValue(2 * Index + 1, AValue);
end;

procedure TTyTrackRange.Assign(Source: TPersistent);
begin
  if Source is TTyTrackRange then
  begin
    FLow := TTyTrackRange(Source).FLow;
    FHigh := TTyTrackRange(Source).FHigh;
    Changed(True);
  end
  else
    inherited Assign(Source);
end;

{ TTyTrackRanges }

constructor TTyTrackRanges.Create(AOwner: TTyCustomRangeTrackBar);
begin
  inherited Create(AOwner, TTyTrackRange);
end;

function TTyTrackRanges.GetItem(AIndex: Integer): TTyTrackRange;
begin
  Result := TTyTrackRange(inherited Items[AIndex]);
end;

procedure TTyTrackRanges.SetItem(AIndex: Integer; AValue: TTyTrackRange);
begin
  inherited Items[AIndex] := AValue;
end;

function TTyTrackRanges.Add: TTyTrackRange;
begin
  Result := TTyTrackRange(inherited Add);
end;

procedure TTyTrackRanges.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TTyCustomRangeTrackBar then
    TTyCustomRangeTrackBar(Owner).RangesChanged;
end;

{ TTyCustomRangeTrackBar }

procedure TTyCustomRangeTrackBar.ReadState(Reader: TReader);
var
  retired: TTyRetiredPaths;
begin
  retired := TTyRetiredPaths.Create(Reader, Self, ['ChildSizing']);
  try
    inherited ReadState(Reader);
  finally
    retired.Free;
  end;
end;

constructor TTyCustomRangeTrackBar.Create(AOwner: TComponent);
var
  r: TTyTrackRange;
begin
  inherited Create(AOwner);
  FSelectedID := -1;
  FNewRangeWidth := 10;
  FRanges := TTyTrackRanges.Create(Self);
  FRanges.BeginUpdate;
  try
    r := FRanges.Add;
    r.FLow := 25;
    r.FHigh := 75;
  finally
    FRanges.EndUpdate;
  end;
end;

destructor TTyCustomRangeTrackBar.Destroy;
begin
  FreeAndNil(FRanges);
  inherited Destroy;
end;

function TTyCustomRangeTrackBar.GetStyleTypeKey: string;
begin
  Result := 'TyRangeTrackBar';
end;

procedure TTyCustomRangeTrackBar.SetRanges(AValue: TTyTrackRanges);
begin
  FRanges.Assign(AValue);
end;

function TTyCustomRangeTrackBar.RangesHeldRaw: Boolean;
begin
  Result := (csLoading in ComponentState) or (FRanges = nil) or (FRanges.UpdateCount > 0)
    or (ThumbCount <> 2 * FRanges.Count);
end;

procedure TTyCustomRangeTrackBar.SortRangeItems;

  function Key(R: TTyTrackRange): Integer;
  begin
    if R.FLow <= R.FHigh then Result := R.FLow else Result := R.FHigh;
  end;

var
  i, j: Integer;
  it: TTyTrackRange;
begin
  for i := 1 to FRanges.Count - 1 do
  begin
    it := FRanges[i];
    j := i;
    while (j > 0) and (Key(FRanges[j - 1]) > Key(it)) do Dec(j);
    if j <> i then it.Index := j;
  end;
end;

procedure TTyCustomRangeTrackBar.RememberSelection(AIndex: Integer);
begin
  if (FRanges <> nil) and (AIndex >= 0) and (AIndex div 2 < FRanges.Count) then
  begin
    FSelectedID := FRanges[AIndex div 2].ID;
    FSelectedHigh := Odd(AIndex);
  end
  else
    FSelectedID := -1;
end;

procedure TTyCustomRangeTrackBar.RangesChanged;
var
  v: array of Integer;
  i, selID, prev, sel: Integer;
  it: TCollectionItem;
begin
  if (FRanges = nil) or FSyncing or (csLoading in ComponentState)
     or (csDestroying in ComponentState) then
    Exit;
  selID := FSelectedID;
  prev := FSelectedThumb;
  sel := -1;
  BeginFollowThumbs;
  BeginDeferChange;
  try
    FSyncing := True;
    try
      { In order first, so each range keeps its own values: the values are paired off by position
        below, and a range sorted in ahead of others would otherwise take over their values. }
      SortRangeItems;
      v := nil;
      SetLength(v, 2 * FRanges.Count);
      for i := 0 to FRanges.Count - 1 do
      begin
        v[2 * i] := FRanges[i].FLow;
        v[2 * i + 1] := FRanges[i].FHigh;
      end;
      { Held aside while the thumbs are rebuilt: a shorter list would drop it with an
        OnThumbSelect(-1) of its own before the real answer below. }
      FSelectedThumb := -1;
      SetThumbValues(v);
    finally
      FSyncing := False;
    end;
    { The selection goes with its range to wherever the sort put it, the same end of it; a range
      that is gone takes the selection along. In place before OnChange, so a handler sees the
      thumbs and the selection agree; reported after it, as before. }
    it := nil;
    if selID >= 0 then it := FRanges.FindItemID(selID);
    if it <> nil then sel := 2 * it.Index + Ord(FSelectedHigh);
    if sel >= ThumbCount then sel := -1;
    FSelectedThumb := sel;
    EndFollowThumbs;
  finally
    EndDeferChange;   // #182: the rebuild is over -- a handler's change goes through in full
  end;
  { One OnThumbSelect if that is a new index -- unless the handler's own change moved the
    selection again, which has reported itself. }
  if (sel <> prev) and (FSelectedThumb = sel) then
  begin
    Invalidate;
    DoThumbSelect(sel);
  end;
end;

procedure TTyCustomRangeTrackBar.DoThumbSelect(AIndex: Integer);
begin
  RememberSelection(AIndex);
  inherited DoThumbSelect(AIndex);
end;

procedure TTyCustomRangeTrackBar.ValuesChanged;
var
  i: Integer;
begin
  inherited ValuesChanged;
  { #182: between BeginUpdate and EndUpdate the ranges hold what was set on them, raw: a Min,
    Max or MinGap change meanwhile settles the thumbs, not them; EndUpdate settles both. }
  if (FRanges = nil) or (FRanges.UpdateCount > 0) or (ThumbCount <> 2 * FRanges.Count) then
    Exit;
  for i := 0 to FRanges.Count - 1 do
  begin
    FRanges[i].FLow := ThumbValues[2 * i];
    FRanges[i].FHigh := ThumbValues[2 * i + 1];
  end;
end;

function TTyCustomRangeTrackBar.HoldThumbValue(AIndex, AValue: Integer): Boolean;
begin
  Result := (FRanges <> nil) and (FRanges.UpdateCount > 0) and (AIndex div 2 < FRanges.Count);
  if not Result then Exit;
  if Odd(AIndex) then FRanges[AIndex div 2].FHigh := AValue
  else FRanges[AIndex div 2].FLow := AValue;
end;

function TTyCustomRangeTrackBar.ClampCrossing(AIndex, AValue: Integer): Integer;
var
  k, n, lo, hi: Integer;
begin
  Result := inherited ClampCrossing(AIndex, AValue);
  k := AIndex - AIndex mod 2;   // the range's lower end
  n := ThumbCount;
  if k + 1 >= n then Exit;
  { MinGap from the range before and the range after -- never tighter than where the range's
    own ends are already: values set from code under AllowCrossing may stand closer. }
  if k > 0 then
  begin
    lo := FValues[k - 1] + MinGap;
    if lo > FValues[k] then lo := FValues[k];
    if Result < lo then Result := lo;
  end;
  if k + 2 < n then
  begin
    hi := FValues[k + 2] - MinGap;
    if hi < FValues[k + 1] then hi := FValues[k + 1];
    if Result > hi then Result := hi;
  end;
end;

procedure TTyCustomRangeTrackBar.Loaded;
var
  v: array of Integer;
  i: Integer;
begin
  { Still loading: the ranges' values are handed over as read; inherited Loaded sorts them. }
  v := nil;
  SetLength(v, 2 * FRanges.Count);
  for i := 0 to FRanges.Count - 1 do
  begin
    v[2 * i] := FRanges[i].FLow;
    v[2 * i + 1] := FRanges[i].FHigh;
  end;
  SetThumbValues(v);
  inherited Loaded;
  { No OnThumbSelect while reading: note the selection's range here instead. }
  RememberSelection(FSelectedThumb);
  SnapThumbKeys;
end;

function TTyCustomRangeTrackBar.ThumbKey(AIndex: Integer): Integer;
begin
  { The range's ID and the end of it. }
  if (FRanges <> nil) and (AIndex >= 0) and (AIndex div 2 < FRanges.Count) then
    Result := 2 * FRanges[AIndex div 2].ID + Ord(Odd(AIndex))
  else
    Result := -1;
end;

procedure TTyCustomRangeTrackBar.ReadNoRanges(Reader: TReader);
begin
  if Reader.ReadBoolean then FRanges.Clear;
end;

procedure TTyCustomRangeTrackBar.WriteNoRanges(Writer: TWriter);
begin
  Writer.WriteBoolean(True);
end;

procedure TTyCustomRangeTrackBar.DefineProperties(Filer: TFiler);

  function NoneLeft: Boolean;
  begin
    Result := FRanges.Count = 0;
    { An inherited form: only when the ancestor still had ranges. }
    if Result and (Filer.Ancestor is TTyCustomRangeTrackBar) then
      Result := TTyCustomRangeTrackBar(Filer.Ancestor).FRanges.Count > 0;
  end;

begin
  inherited DefineProperties(Filer);
  Filer.DefineProperty('NoRanges', @ReadNoRanges, @WriteNoRanges, NoneLeft);
end;

function TTyCustomRangeTrackBar.SegmentStyle(AIndex: Integer; out ATypeKey,
  AStyleClass: string): Boolean;
begin
  Result := inherited SegmentStyle(AIndex, ATypeKey, AStyleClass);
  if Odd(AIndex) and (AIndex < ThumbCount) then
  begin
    ATypeKey := TyTrackSelectionKey;
    AStyleClass := '';
    Result := True;
  end;
end;

function TTyCustomRangeTrackBar.AddUserThumb(AValue: Integer): Integer;
begin
  Result := -1;
end;

function TTyCustomRangeTrackBar.GetAllowUserRanges: Boolean;
begin
  Result := AllowUserThumbs;
end;

procedure TTyCustomRangeTrackBar.SetAllowUserRanges(AValue: Boolean);
begin
  AllowUserThumbs := AValue;
end;

procedure TTyCustomRangeTrackBar.SetNewRangeWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  FNewRangeWidth := AValue;
end;

function TTyCustomRangeTrackBar.UserAddThumb(AValue: Integer): Integer;
var
  n, k, gap, lo, hi, a, b, id: Integer;
  r: TTyTrackRange;
begin
  Result := -1;
  n := ThumbCount;
  if (MaxThumbs > 0) and (n + 2 > MaxThumbs) then Exit;
  k := 0;
  while (k < n) and (ThumbValues[k] <= AValue) do Inc(k);
  { Past an odd number of ends: inside a range (its lower end at or below the press). }
  if Odd(k) then Exit;
  gap := EffectiveGap;
  lo := Min;
  hi := Max;
  if hi < lo then hi := lo;
  if (k > 0) and (ThumbValues[k - 1] + gap > lo) then lo := ThumbValues[k - 1] + gap;
  if (k < n) and (ThumbValues[k] - gap < hi) then hi := ThumbValues[k] - gap;
  a := AValue - FNewRangeWidth div 2;
  b := a + FNewRangeWidth;
  if a < lo then a := lo;
  if b > hi then b := hi;
  if (b < a) or (b - a < gap) then Exit;
  FRanges.BeginUpdate;
  try
    r := FRanges.Add;
    r.FLow := a;
    r.FHigh := b;
    id := r.ID;
  finally
    FRanges.EndUpdate;
  end;
  { #182: found again by its ID -- the OnChange that EndUpdate fires may have deleted it. }
  r := TTyTrackRange(FRanges.FindItemID(id));
  if r = nil then Exit;
  Result := 2 * r.Index;
  if Result + 1 >= ThumbCount then Result := -1;
end;

function TTyCustomRangeTrackBar.DragsAnAddedThumb: Boolean;
begin
  Result := False;
end;

function TTyCustomRangeTrackBar.SpanAtPoint(X, Y: Integer): Integer;
var
  i, pos, lo, hi: Integer;
begin
  Result := -1;
  if Orientation = toVertical then pos := Y else pos := X;
  for i := 0 to FRanges.Count - 1 do
  begin
    if 2 * i + 1 >= ThumbCount then Break;
    SegmentSpan(2 * i + 1, Font.PixelsPerInch, lo, hi);
    if (pos >= lo) and (pos <= hi) then Exit(2 * i);
  end;
end;

function TTyCustomRangeTrackBar.DrawnRemoving(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (RemovingThumb >= 0) and (AIndex div 2 = RemovingThumb div 2);
end;

function TTyCustomRangeTrackBar.SegmentDrawnRemoving(AIndex: Integer): Boolean;
begin
  Result := Odd(AIndex) and (RemovingThumb >= 0) and (AIndex div 2 = RemovingThumb div 2);
end;

procedure TTyCustomRangeTrackBar.RemoveThumb(AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex div 2 < FRanges.Count) then FRanges.Delete(AIndex div 2);
end;

function TTyCustomRangeTrackBar.GetLowValue: Integer;
begin
  if FRanges.Count = 0 then Result := 0
  else Result := FRanges[0].Low;
end;

procedure TTyCustomRangeTrackBar.SetLowValue(AValue: Integer);
begin
  if FRanges.Count = 0 then FRanges.Add;
  FRanges[0].Low := AValue;
end;

function TTyCustomRangeTrackBar.GetHighValue: Integer;
begin
  if FRanges.Count = 0 then Result := 0
  else Result := FRanges[0].High;
end;

procedure TTyCustomRangeTrackBar.SetHighValue(AValue: Integer);
begin
  if FRanges.Count = 0 then FRanges.Add;
  FRanges[0].High := AValue;
end;

{ TTyTrackThumbItem }

constructor TTyTrackThumbItem.Create(ACollection: TCollection);
begin
  { Before inherited: adding the item tells the bar, which reads the new thumb's value. A thumb
    added at the end starts at Max, after every thumb there is. }
  FColor := clDefault;
  FEnabled := True;
  if (ACollection is TTyTrackThumbs)
     and (TTyTrackThumbs(ACollection).Owner is TTyCustomMultiTrackBar) then
    FValue := TTyCustomMultiTrackBar(TTyTrackThumbs(ACollection).Owner).Max;
  inherited Create(ACollection);
end;

function TTyTrackThumbItem.Bar: TTyCustomMultiTrackBar;
begin
  Result := nil;
  if (Collection is TTyTrackThumbs) and (TTyTrackThumbs(Collection).Owner is TTyCustomMultiTrackBar) then
    Result := TTyCustomMultiTrackBar(TTyTrackThumbs(Collection).Owner);
end;

procedure TTyTrackThumbItem.SetValue(AValue: Integer);
var
  b: TTyCustomMultiTrackBar;
begin
  b := Bar;
  if (b = nil) or b.ThumbsHeldRaw then FValue := AValue
  else b.SetThumbValue(Index, AValue);           // ValuesChanged writes FValue back
end;

procedure TTyTrackThumbItem.SetColor(AValue: TColor);
begin
  if FColor = AValue then Exit;
  FColor := AValue;
  Changed(False);
end;

procedure TTyTrackThumbItem.SetHint(const AValue: TTranslateString);
begin
  if FHint = AValue then Exit;
  FHint := AValue;
  Changed(False);
end;

procedure TTyTrackThumbItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then Exit;
  FEnabled := AValue;
  Changed(False);
end;

procedure TTyTrackThumbItem.SetStyleClass(const AValue: string);
begin
  if FStyleClass = AValue then Exit;
  FStyleClass := AValue;
  Changed(False);
end;

procedure TTyTrackThumbItem.Assign(Source: TPersistent);
var
  src: TTyTrackThumbItem;
begin
  if Source is TTyTrackThumbItem then
  begin
    src := TTyTrackThumbItem(Source);
    FValue := src.FValue;
    FColor := src.FColor;
    FHint := src.FHint;
    FEnabled := src.FEnabled;
    FStyleClass := src.FStyleClass;
    Changed(True);
  end
  else
    inherited Assign(Source);
end;

{ TTyTrackThumbs }

constructor TTyTrackThumbs.Create(AOwner: TTyCustomMultiTrackBar);
begin
  inherited Create(AOwner, TTyTrackThumbItem);
end;

function TTyTrackThumbs.GetItem(AIndex: Integer): TTyTrackThumbItem;
begin
  Result := TTyTrackThumbItem(inherited Items[AIndex]);
end;

procedure TTyTrackThumbs.SetItem(AIndex: Integer; AValue: TTyTrackThumbItem);
begin
  inherited Items[AIndex] := AValue;
end;

function TTyTrackThumbs.Add: TTyTrackThumbItem;
begin
  Result := TTyTrackThumbItem(inherited Add);
end;

procedure TTyTrackThumbs.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if not (Owner is TTyCustomMultiTrackBar) then Exit;
  { One item's look changed: repaint -- and a thumb disabled now is dropped from the drag, the
    hover and the selection. The collection changed shape: rebuild the thumbs. }
  if Item <> nil then
  begin
    TTyCustomMultiTrackBar(Owner).DropDisabledThumbs;
    TTyCustomMultiTrackBar(Owner).Invalidate;
  end
  else TTyCustomMultiTrackBar(Owner).ThumbsChanged;
end;

{ TTyTrackSegmentItem }

procedure TTyTrackSegmentItem.SetStyleClass(const AValue: string);
begin
  if FStyleClass = AValue then Exit;
  FStyleClass := AValue;
  Changed(False);
end;

procedure TTyTrackSegmentItem.Assign(Source: TPersistent);
begin
  if Source is TTyTrackSegmentItem then
  begin
    FStyleClass := TTyTrackSegmentItem(Source).FStyleClass;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

{ TTyTrackSegments }

constructor TTyTrackSegments.Create(AOwner: TTyCustomMultiTrackBar);
begin
  inherited Create(AOwner, TTyTrackSegmentItem);
end;

function TTyTrackSegments.GetItem(AIndex: Integer): TTyTrackSegmentItem;
begin
  Result := TTyTrackSegmentItem(inherited Items[AIndex]);
end;

procedure TTyTrackSegments.SetItem(AIndex: Integer; AValue: TTyTrackSegmentItem);
begin
  inherited Items[AIndex] := AValue;
end;

function TTyTrackSegments.Add: TTyTrackSegmentItem;
begin
  Result := TTyTrackSegmentItem(inherited Add);
end;

procedure TTyTrackSegments.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TTyCustomMultiTrackBar then
    TTyCustomMultiTrackBar(Owner).Invalidate;
end;

{ TTyCustomMultiTrackBar }

procedure TTyCustomMultiTrackBar.ReadState(Reader: TReader);
var
  retired: TTyRetiredPaths;
begin
  retired := TTyRetiredPaths.Create(Reader, Self, ['ChildSizing']);
  try
    inherited ReadState(Reader);
  finally
    retired.Free;
  end;
end;

constructor TTyCustomMultiTrackBar.Create(AOwner: TComponent);
const
  CDefaults: array[0..2] of Integer = (25, 50, 75);
var
  i: Integer;
begin
  inherited Create(AOwner);
  FSelectedID := -1;
  FSegments := TTyTrackSegments.Create(Self);
  FThumbs := TTyTrackThumbs.Create(Self);
  FThumbs.BeginUpdate;
  try
    for i := 0 to High(CDefaults) do
      FThumbs.Add.FValue := CDefaults[i];
  finally
    FThumbs.EndUpdate;
  end;
end;

destructor TTyCustomMultiTrackBar.Destroy;
begin
  FreeAndNil(FThumbs);
  FreeAndNil(FSegments);
  inherited Destroy;
end;

function TTyCustomMultiTrackBar.GetStyleTypeKey: string;
begin
  Result := 'TyMultiTrackBar';
end;

procedure TTyCustomMultiTrackBar.SetThumbs(AValue: TTyTrackThumbs);
begin
  FThumbs.Assign(AValue);
end;

procedure TTyCustomMultiTrackBar.SetSegments(AValue: TTyTrackSegments);
begin
  FSegments.Assign(AValue);
end;

function TTyCustomMultiTrackBar.ThumbsHeldRaw: Boolean;
begin
  Result := (csLoading in ComponentState) or (FThumbs = nil) or (FThumbs.UpdateCount > 0)
    or FSyncing or (ThumbCount <> FThumbs.Count);
end;

procedure TTyCustomMultiTrackBar.SortThumbItems;
var
  i, j: Integer;
  it: TTyTrackThumbItem;
begin
  for i := 1 to FThumbs.Count - 1 do
  begin
    it := FThumbs[i];
    j := i;
    while (j > 0) and (FThumbs[j - 1].FValue > it.FValue) do Dec(j);
    if j <> i then it.Index := j;
  end;
end;

procedure TTyCustomMultiTrackBar.PushThumbItems;
var
  v: array of Integer;
  i: Integer;
begin
  v := nil;
  SetLength(v, FThumbs.Count);
  for i := 0 to FThumbs.Count - 1 do
    v[i] := FThumbs[i].FValue;
  SetThumbValues(v);
end;

procedure TTyCustomMultiTrackBar.ThumbsChanged;
var
  selID, prev, sel: Integer;
  it: TCollectionItem;
begin
  if (FThumbs = nil) or FSyncing or (csLoading in ComponentState)
     or (csDestroying in ComponentState) then
    Exit;
  selID := FSelectedID;
  prev := FSelectedThumb;
  sel := -1;
  BeginFollowThumbs;
  BeginDeferChange;
  try
    FSyncing := True;
    try
      { In order first, so each thumb's colour, hint and class stay with its value. }
      SortThumbItems;
      { Held aside while the thumbs are rebuilt: a shorter list would drop it with an
        OnThumbSelect(-1) of its own before the real answer below. }
      FSelectedThumb := -1;
      PushThumbItems;
    finally
      FSyncing := False;
    end;
    { The selection goes with its item to wherever the sort put it; an item that is gone takes
      the selection along. In place before OnChange, reported after it (see RangesChanged). }
    it := nil;
    if selID >= 0 then it := FThumbs.FindItemID(selID);
    if it <> nil then sel := it.Index;
    if (sel >= ThumbCount) or ((sel >= 0) and not ThumbEnabled(sel)) then sel := -1;
    FSelectedThumb := sel;
    EndFollowThumbs;
  finally
    EndDeferChange;   // #182: see RangesChanged
  end;
  if (sel <> prev) and (FSelectedThumb = sel) then
  begin
    Invalidate;
    DoThumbSelect(sel);
  end;
end;

procedure TTyCustomMultiTrackBar.ThumbIndexMoved(AFrom, ATo: Integer);
begin
  inherited ThumbIndexMoved(AFrom, ATo);
  if (FThumbs = nil) or (AFrom >= FThumbs.Count) or (ATo >= FThumbs.Count) then Exit;
  { The item goes where its thumb went; the move reports back through the collection, which
    must not rebuild the thumbs from it. }
  FSyncing := True;
  try
    FThumbs[AFrom].Index := ATo;
  finally
    FSyncing := False;
  end;
end;

function TTyCustomMultiTrackBar.AddUserThumb(AValue: Integer): Integer;
var
  it: TTyTrackThumbItem;
  id: Integer;
begin
  { One change for the collection: added and given its value, then put in order. }
  FThumbs.BeginUpdate;
  try
    it := FThumbs.Add;
    it.FValue := AValue;
    id := it.ID;
  finally
    FThumbs.EndUpdate;
  end;
  { #182: found again by its ID -- the OnChange that EndUpdate fires may have deleted it. }
  it := TTyTrackThumbItem(FThumbs.FindItemID(id));
  if it = nil then Result := -1 else Result := it.Index;
end;

procedure TTyCustomMultiTrackBar.RemoveThumb(AIndex: Integer);
begin
  { The collection tells the bar, which drops the thumb and the selection that was on it. }
  FThumbs.Delete(AIndex);
end;

procedure TTyCustomMultiTrackBar.DoThumbSelect(AIndex: Integer);
begin
  if (FThumbs <> nil) and (AIndex >= 0) and (AIndex < FThumbs.Count) then
    FSelectedID := FThumbs[AIndex].ID
  else
    FSelectedID := -1;
  inherited DoThumbSelect(AIndex);
end;

procedure TTyCustomMultiTrackBar.ValuesChanged;
var
  i: Integer;
begin
  inherited ValuesChanged;
  { #182: see TTyCustomRangeTrackBar.ValuesChanged. }
  if (FThumbs = nil) or (FThumbs.UpdateCount > 0) or (ThumbCount <> FThumbs.Count) then Exit;
  for i := 0 to FThumbs.Count - 1 do
    FThumbs[i].FValue := ThumbValues[i];
end;

function TTyCustomMultiTrackBar.HoldThumbValue(AIndex, AValue: Integer): Boolean;
begin
  Result := (FThumbs <> nil) and (FThumbs.UpdateCount > 0) and (AIndex < FThumbs.Count);
  if Result then FThumbs[AIndex].FValue := AValue;
end;

procedure TTyCustomMultiTrackBar.Loaded;
begin
  { Still loading: the items as read, put in order, are handed over; inherited Loaded settles
    the values. }
  FSyncing := True;
  try
    SortThumbItems;
    PushThumbItems;
  finally
    FSyncing := False;
  end;
  inherited Loaded;
  SnapThumbKeys;
end;

function TTyCustomMultiTrackBar.ThumbKey(AIndex: Integer): Integer;
begin
  if (FThumbs <> nil) and (AIndex >= 0) and (AIndex < FThumbs.Count) then
    Result := FThumbs[AIndex].ID
  else
    Result := -1;
end;

procedure TTyCustomMultiTrackBar.ReadNoThumbs(Reader: TReader);
begin
  if Reader.ReadBoolean then FThumbs.Clear;
end;

procedure TTyCustomMultiTrackBar.WriteNoThumbs(Writer: TWriter);
begin
  Writer.WriteBoolean(True);
end;

procedure TTyCustomMultiTrackBar.DefineProperties(Filer: TFiler);

  function NoneLeft: Boolean;
  begin
    Result := FThumbs.Count = 0;
    { An inherited form: only when the ancestor still had thumbs. }
    if Result and (Filer.Ancestor is TTyCustomMultiTrackBar) then
      Result := TTyCustomMultiTrackBar(Filer.Ancestor).FThumbs.Count > 0;
  end;

begin
  inherited DefineProperties(Filer);
  Filer.DefineProperty('NoThumbs', @ReadNoThumbs, @WriteNoThumbs, NoneLeft);
end;

function TTyCustomMultiTrackBar.ThumbEnabled(AIndex: Integer): Boolean;
begin
  if (FThumbs <> nil) and (AIndex >= 0) and (AIndex < FThumbs.Count) then
    Result := FThumbs[AIndex].Enabled
  else
    Result := inherited ThumbEnabled(AIndex);
end;

function TTyCustomMultiTrackBar.ThumbColor(AIndex: Integer): TColor;
begin
  if (FThumbs <> nil) and (AIndex >= 0) and (AIndex < FThumbs.Count) then
    Result := FThumbs[AIndex].Color
  else
    Result := inherited ThumbColor(AIndex);
end;

function TTyCustomMultiTrackBar.ThumbStyleClass(AIndex: Integer): string;
begin
  if (FThumbs <> nil) and (AIndex >= 0) and (AIndex < FThumbs.Count) then
    Result := FThumbs[AIndex].StyleClass
  else
    Result := inherited ThumbStyleClass(AIndex);
end;

function TTyCustomMultiTrackBar.ThumbHint(AIndex: Integer): string;
begin
  if (FThumbs <> nil) and (AIndex >= 0) and (AIndex < FThumbs.Count) then
    Result := FThumbs[AIndex].Hint
  else
    Result := inherited ThumbHint(AIndex);
end;

function TTyCustomMultiTrackBar.SegmentStyle(AIndex: Integer; out ATypeKey,
  AStyleClass: string): Boolean;
begin
  Result := inherited SegmentStyle(AIndex, ATypeKey, AStyleClass);
  if (FSegments <> nil) and (AIndex >= 0) and (AIndex < FSegments.Count)
     and (FSegments[AIndex].StyleClass <> '') then
  begin
    ATypeKey := TyTrackSegmentKey;
    AStyleClass := FSegments[AIndex].StyleClass;
    Result := True;
  end;
end;

{ TTyCustomGradientTrackBar }

{ A TColor as an opaque TTyColor. }
function StopTyColor(AColor: TColor): TTyColor;
var
  c: TColor;
begin
  c := ColorToRGB(AColor);
  Result := TyRGB(Red(c), Green(c), Blue(c));
end;

constructor TTyCustomGradientTrackBar.Create(AOwner: TComponent);
var
  it: TTyTrackThumbItem;
begin
  inherited Create(AOwner);
  AllowCrossing := True;
  AllowUserThumbs := True;
  MinThumbs := 2;
  { Two stops, black to white: the colours are the gradient's data, not a look. }
  Thumbs.BeginUpdate;
  try
    Thumbs.Clear;
    it := Thumbs.Add;
    it.Value := Min;
    it.Color := clBlack;
    it := Thumbs.Add;
    it.Value := Max;
    it.Color := clWhite;
  finally
    Thumbs.EndUpdate;
  end;
end;

function TTyCustomGradientTrackBar.GetStyleTypeKey: string;
begin
  Result := 'TyGradientTrackBar';
end;

function TTyCustomGradientTrackBar.ThumbStyleClass(AIndex: Integer): string;
begin
  Result := Trim(inherited ThumbStyleClass(AIndex) + ' ' + TyTrackStopClass);
end;

function TTyCustomGradientTrackBar.ColorAtValue(AValue: Integer): TColor;
var
  i, a, b: Integer;
  ca, cb: TColor;
  t: Double;
begin
  Result := clDefault;
  a := -1;
  b := -1;
  { The items are in order of value: the last coloured stop at or below AValue, and the
    first one above it. }
  for i := 0 to Thumbs.Count - 1 do
  begin
    if Thumbs[i].Color = clDefault then Continue;
    if Thumbs[i].Value <= AValue then a := i
    else if b < 0 then b := i;
  end;
  if (a < 0) and (b < 0) then Exit;
  if b < 0 then Exit(Thumbs[a].Color);
  if a < 0 then Exit(Thumbs[b].Color);
  if Thumbs[a].Value = AValue then Exit(Thumbs[a].Color);
  { In between: blended channel by channel in plain sRGB, as the painter blends every
    gradient, so the new stop is where the gradient already was. }
  ca := ColorToRGB(Thumbs[a].Color);
  cb := ColorToRGB(Thumbs[b].Color);
  t := (AValue - Thumbs[a].Value) / (Thumbs[b].Value - Thumbs[a].Value);
  Result := RGBToColor(
    Round(Red(ca) + (Red(cb) - Red(ca)) * t),
    Round(Green(ca) + (Green(cb) - Green(ca)) * t),
    Round(Blue(ca) + (Blue(cb) - Blue(ca)) * t));
end;

function TTyCustomGradientTrackBar.AddUserThumb(AValue: Integer): Integer;
var
  it: TTyTrackThumbItem;
  c: TColor;
  id: Integer;
begin
  c := ColorAtValue(AValue);
  { One change for the collection: added with its value and colour, then put in order. }
  Thumbs.BeginUpdate;
  try
    it := Thumbs.Add;
    it.Value := AValue;
    it.Color := c;
    id := it.ID;
  finally
    Thumbs.EndUpdate;
  end;
  { #182: see TTyCustomMultiTrackBar.AddUserThumb }
  it := TTyTrackThumbItem(Thumbs.FindItemID(id));
  if it = nil then Result := -1 else Result := it.Index;
end;

function TTyCustomGradientTrackBar.Gradient: TTyGradStops;
var
  i, n: Integer;
  span: Double;
begin
  Result := nil;
  span := Double(Max) - Min;
  n := 0;
  SetLength(Result, Thumbs.Count);
  for i := 0 to Thumbs.Count - 1 do
  begin
    if Thumbs[i].Color = clDefault then Continue;
    Result[n].Color := StopTyColor(Thumbs[i].Color);
    if span <= 0 then Result[n].Pos := 0
    else Result[n].Pos := (Thumbs[i].Value - Min) / span;
    Inc(n);
  end;
  SetLength(Result, n);
end;

function TTyCustomGradientTrackBar.GradientFill(AAngleDeg: Single): TTyFill;
var
  g: TTyGradStops;
  i, n: Integer;
begin
  Result := Default(TTyFill);
  g := Gradient;
  n := Length(g);
  if n = 0 then Exit;
  if n = 1 then
  begin
    Result.Kind := tfkSolid;
    Result.Color := g[0].Color;
    Exit;
  end;
  Result.Kind := tfkLinearGradient;
  Result.GradAngleDeg := AAngleDeg;
  Result.GradFrom := g[0].Color;
  Result.GradTo := g[n - 1].Color;
  SetLength(Result.GradStops, n);
  for i := 0 to n - 1 do
    Result.GradStops[i] := g[i];
end;

function TTyCustomGradientTrackBar.TrackAngle: Single;
begin
  { Gradient angles: 0 runs left to right, 90 top to bottom. Min is where the value axis
    starts: the left, the right when Reversed; the bottom on a vertical bar (Max at the
    top), the top when Reversed. }
  if Orientation = toVertical then
  begin
    if Inverted then Result := 270 else Result := 90;
  end
  else if Inverted then Result := 180
  else Result := 0;
end;

procedure TTyCustomGradientTrackBar.PaintGroove(APainter: TTyPainter; const AGroove: TRect;
  AMainLen, APPI: Integer);
var
  St: TTyStyleSet;
  F, Solid: TTyFill;
  g: TTyGradStops;
  TW, a, b, lo, hi, r: Integer;
  RLo, RMid, RHi: TRect;
  cLo, cHi, cMid: TTyCorners;
  lowColor, highColor: TTyColor;
begin
  F := GradientFill(TrackAngle);
  if F.Kind = tfkNone then
  begin
    inherited PaintGroove(APainter, AGroove, AMainLen, APPI);
    Exit;
  end;
  St := ActiveController.Model.ResolveStyle('TyTrackGroove', '', []);
  r := St.BorderRadius;
  g := Gradient;
  { Main-axis offsets of the centres of a thumb at Min and at Max: the gradient runs between
    them, as the stops sit at their thumbs' centres. }
  TW := ThumbLenAt(APPI);   // #237: the centres of the thumbs this bar draws
  a := TyTrackThumbOffset(AMainLen, TW, Min, Max, Min, Inverted) + TW div 2;
  b := TyTrackThumbOffset(AMainLen, TW, Min, Max, Max, Inverted) + TW div 2;
  if a <= b then
  begin
    lo := a; hi := b;
    lowColor := g[0].Color; highColor := g[High(g)].Color;
  end
  else
  begin
    lo := b; hi := a;
    lowColor := g[High(g)].Color; highColor := g[0].Color;
  end;
  cMid := TyUniformCorners(0);
  cLo := cMid;
  cHi := cMid;
  if Orientation = toVertical then
  begin
    RLo := Rect(AGroove.Left, AGroove.Top, AGroove.Right, AGroove.Top + lo);
    RMid := Rect(AGroove.Left, AGroove.Top + lo, AGroove.Right, AGroove.Top + hi);
    RHi := Rect(AGroove.Left, AGroove.Top + hi, AGroove.Right, AGroove.Bottom);
    cLo.TL := r; cLo.TR := r;
    cHi.BL := r; cHi.BR := r;
  end
  else
  begin
    RLo := Rect(AGroove.Left, AGroove.Top, AGroove.Left + lo, AGroove.Bottom);
    RMid := Rect(AGroove.Left + lo, AGroove.Top, AGroove.Left + hi, AGroove.Bottom);
    RHi := Rect(AGroove.Left + hi, AGroove.Top, AGroove.Right, AGroove.Bottom);
    cLo.TL := r; cLo.BL := r;
    cHi.TR := r; cHi.BR := r;
  end;
  Solid := Default(TTyFill);
  Solid.Kind := tfkSolid;
  Solid.Color := lowColor;
  APainter.FillBackground(RLo, Solid, cLo);
  APainter.FillBackground(RMid, F, cMid);
  Solid.Color := highColor;
  APainter.FillBackground(RHi, Solid, cHi);
  { The groove's border, as the theme draws it, over the gradient. }
  Exclude(St.Present, tpBackground);
  TyFillSubElement(APainter, AGroove, St, TyUniformCorners(r));
end;

procedure TTyCustomGradientTrackBar.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  i: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  { The second press of a double-click that took a stop (an enabled one under the pointer):
    its colour is edited, and the press drags nothing. A press OnTrackClick took, or one on
    a disabled stop, has no stop. }
  if (Button = mbLeft) and (ssDouble in Shift) and (FDragThumb >= 0)
     and (FDragThumb = ThumbAtPoint(X, Y)) then
  begin
    i := FDragThumb;
    FDragThumb := -1;
    Invalidate;
    EditStopColor(i);
  end;
end;

procedure TTyCustomGradientTrackBar.EditStopColor(AIndex: Integer);
var
  c, old, offered: TColor;
  handled: Boolean;
begin
  if (AIndex < 0) or (AIndex >= Thumbs.Count) then Exit;
  old := Thumbs[AIndex].Color;
  c := old;
  { No colour of its own: start from the one the gradient shows there. }
  if c = clDefault then c := ColorAtValue(Thumbs[AIndex].Value);
  if c = clDefault then c := clBlack;
  offered := c;
  handled := False;
  if Assigned(FOnEditStopColor) then FOnEditStopColor(Self, AIndex, c, handled);
  if not handled and not ExecuteColorDialog(c) then Exit;
  { The handler may have removed stops. Handled with AColor as it came (#182): nothing changes
    -- a stop of no colour of its own does not take the one it was offered. }
  if (AIndex >= Thumbs.Count) or (c = old) or (handled and (c = offered)) then Exit;
  Thumbs[AIndex].Color := c;
  Invalidate;
  DoChange;
end;

function TTyCustomGradientTrackBar.ExecuteColorDialog(var AColor: TColor): Boolean;
var
  d: TTyColorDialog;
begin
  d := TTyColorDialog.Create(nil);
  try
    d.LCLColor := AColor;
    Result := d.Execute;
    if Result then AColor := d.LCLColor;
  finally
    d.Free;
  end;
end;

initialization
  { The final classes' keys fall back to the track bar's, so every theme styles them as it
    styles TTyTrackBar until it says otherwise. }
  TyTryRegisterTypeKeyParent('TyRangeTrackBar', 'TyTrackBar');
  TyTryRegisterTypeKeyParent('TyMultiTrackBar', 'TyTrackBar');
  TyTryRegisterTypeKeyParent('TyGradientTrackBar', 'TyTrackBar');

finalization
  TyUnregisterTypeKeyParent('TyRangeTrackBar');
  TyUnregisterTypeKeyParent('TyMultiTrackBar');
  TyUnregisterTypeKeyParent('TyGradientTrackBar');

end.
