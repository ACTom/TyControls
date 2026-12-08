unit tyControls.Edit;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LazUTF8, LazMethodList, Clipbrd,
  ExtCtrls, StdCtrls,
  BGRABitmap, BGRABitmapTypes, BGRATextBidi,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller, tyControls.UndoStack,
  tyControls.Animation, tyControls.PlatformWS, tyControls.TextMenu
  {$IFDEF LCLCocoa}, LMessages, tyControls.CocoaWS{$ENDIF};
type
  TTyIntArray = array of Integer;

  { One same-direction stretch of a laid-out line: a contiguous half-open range of LOGICAL
    codepoints [First, Last) that the bidirectional algorithm placed at [Left, Right) on
    screen. A line with no right-to-left script in it is one run and this whole apparatus
    stays asleep; "ab<two hebrew letters>cd" is three, the middle one drawn right-to-left.

    The runs are in LOGICAL order (they partition 0..codepoint count) while Left/Right are
    VISUAL, so run[1].Left < run[0].Left is perfectly normal and is exactly the case the
    prefix sum could not express. }
  TTyBidiRun = record
    First, Last: Integer;
    RTL: Boolean;
    Left, Right: Integer;   // device px, relative to the text origin (as MeasureCodepointWidths is)
  end;
  TTyBidiRunArray = array of TTyBidiRun;

  TTyCustomEdit = class(TTyCustomControl, ITyTextEditActions, ITyImeEditable)
  private
    FText: TCaption;
    FCaret: Integer;      // codepoint index 0..UTF8Length(FText)
    { Which of the two glyphs beside FCaret the caret is standing against.

      A codepoint index stops having ONE screen position the moment the text is
      bidirectional: in "ab<alef><bet>cd" the boundary at index 2 is both "after the b" and
      "before the alef", and those are the two OPPOSITE ends of the Hebrew run. True means
      the caret is drawn against the character BEFORE it (where typing and a rightward walk
      leave it), False against the character AFTER it. Both are legitimate answers and the
      Unicode algorithm does not choose; the operation that last moved the caret does, so
      that is what this remembers.

      True is the default and the value every path that does not care leaves behind, because
      it is what an insertion point means: "the text I just wrote ends here". }
    FCaretAfterPrev: Boolean;
    FSelAnchor: Integer;  // codepoint index; no selection <=> FSelAnchor = FCaret
    FMouseSelecting: Boolean;  // true while left button held for drag-select
    // The arrow over the trailing widget (#84): set while the pointer is over TrailingZone,
    // with the control's own cursor kept to be put back when it leaves.
    FTrailingArrow: Boolean;
    FCursorBeforeTrailing: TCursor;
    { #334: this focus visit -- set as DoEnter starts, cleared as DoExit starts. Focused itself
      answers late or early inside those two on some widgetsets. }
    FFocusVisit: Boolean;
    // Multi-click sequence tracking (LCL has no native triple-click): the last press's
    // client position + tick and the running count, advanced by TyAdvanceClickCount.
    // 1 = caret, 2 = word, 3 = line.
    FClickCount: Integer;
    FLastClickTick: QWord;
    FLastClickX, FLastClickY: Integer;
    // The default themed right-click menu (tyControls.TextMenu). nil until a context
    // popup is first raised on this edit; freed in Destroy.
    FTextMenu: TTyTextEditMenu;
    FScrollX: Integer;    // horizontal scroll offset in device px (>= 0)
    // Width cache
    FWidthCache: TTyIntArray;
    FWidthCacheValid: Boolean;
    FWidthCacheFontName: string;
    FWidthCacheFontSize: Integer;   // effective pt (after EffectiveFontSize)
    FWidthCachePPI: Integer;
    FWidthCachePassword: string;    // password char active when cache was built
    { --- Bidirectional layout cache; see EnsureBidiLayout for the whole argument ---
      FBidiHasRTL is THE GATE's answer, kept rather than recomputed: whether the text needs
      reordering depends on the text alone, so a font or PPI change cannot flip it and a
      left-to-right field pays one Boolean test per caret query rather than a scan. }
    FBidiGateValid: Boolean;
    FBidiHasRTL: Boolean;
    FBidiValid: Boolean;            // the arrays below match the key fields below
    FBidiActive: Boolean;           // ...and there is something in them worth using
    FBidiRuns: TTyBidiRunArray;     // logical order
    FBidiOrder: TTyIntArray;        // run indices, LEFT-to-RIGHT on screen
    { The x of caret boundary i measured inside the run that owns the character AFTER it
      (Lead) and inside the run that owns the character BEFORE it (Trail). They differ only
      at a direction boundary -- which is the entire point, since that is where one index
      has two positions and BGRA's own GetCaret hands back only the second. }
    FBidiLead: TTyIntArray;
    FBidiTrail: TTyIntArray;
    FBidiKeyFont: string;
    FBidiKeySize: Integer;
    FBidiKeyPPI: Integer;
    FBidiKeyPassword: string;
    // Lazy measuring bitmap (freed in Destroy)
    FMeasureBmp: TBGRABitmap;
    // Undo/redo infrastructure
    FUndoStack: TTyUndoStack;
    FSuspendUndo: Boolean;   // true while a composite op pushes its own step
    FReadOnly: Boolean;
    {$IFDEF LCLCocoa}
    // macOS IME handler (TyCocoaNewImeHandler): created in Create, freed in Destroy, returned from the
    // LM_IM_COMPOSITION message so LCL-Cocoa gives us the caret-following IME view. See tyControls.CocoaWS.
    FCocoaIme: TObject;
    {$ENDIF}
    FMaxLength: Integer;
    FPasswordChar: string;
    FEchoMode: TEchoMode;
    FTextHint: TCaption;
    FAlignment: TAlignment;
    FCharCase: TEditCharCase;
    FNumbersOnly: Boolean;
    FHideSelection: Boolean;
    FModified: Boolean;
    { True only for the duration of a PROGRAMMATIC text write (the published Text setter).
      LCL calls its copy FTextChangedByRealSetText and reads it in exactly one place --
      Change -- to keep `Edit.Text := S` from dirtying the field while typing does
      (include/customedit.inc:615-616). Without the flag the two are indistinguishable,
      which is why a hand-rolled OnChange dirty-tracker can never reproduce Modified. }
    FTextChangeByCode: Boolean;
    FInActionChange: Boolean;
    FSelTextByCode: Boolean;   // inside SetSelText: the program writes, ReadOnly or not (#156)
    FAutoSelect: Boolean;
    FAutoSelected: Boolean;
    FOnChange: TNotifyEvent;
    { Multicast OnChange (LCL stdctrls.pp:853-855 / customedit.inc:91-97). Created lazily:
      an edit that nobody observes must not pay for a TMethodList. }
    FOnChangeHandlers: TMethodList;
    FImeHook: TObject;    // Qt-only IME commit interceptor (nil off Qt); see tyControls.QtWS
    FImeCaretRect: TRect; // caret rect (client device px) cached each paint; fed to the Qt IME query
    // Caret rect (client device px) for the Qt IME candidate window; empty when not focused.
    function GetImeCaretRect: TRect;
    procedure SetText(const AValue: TCaption);
    procedure SetTextHint(const AValue: TCaption);
    procedure SetCaretPos(AValue: Integer);
    procedure SetReadOnly(const AValue: Boolean);
    procedure SetMaxLength(const AValue: Integer);
    procedure SetPasswordChar(const AValue: string);
    procedure SetEchoMode(const AValue: TEchoMode);
    procedure SetHideSelection(const AValue: Boolean);
    procedure SetAlignment(const AValue: TAlignment);
    procedure SetCharCase(const AValue: TEditCharCase);
    // Selection accessors (read = derived from FSelAnchor/FCaret; write = move selection)
    function GetSelStart: Integer;
    function GetSelLength: Integer;
    function GetSelText: string;
    procedure SetSelStart(const AValue: Integer);
    procedure SetSelLength(const AValue: Integer);
    // Selection helpers
    procedure DeleteSelection;
    // Select the word (or the same-class run) surrounding codepoint boundary AIdx --
    // the double-click primitive. Uses IsWordCodepoint to bound a word run, or a run of
    // matching non-word codepoints when the click lands off a word.
    procedure SelectWordAt(AIdx: Integer);
    // Word-wise deletion (splice modelled on DeleteSelection)
    procedure DeleteWordBackward;
    procedure DeleteWordForward;
    { Build (or reuse) the bidirectional run table and the two caret-x arrays for the
      CURRENT display text, font and PPI. Cheap no-op -- one Boolean test -- when the text
      carries no right-to-left script, which is the overwhelmingly common case and the one
      whose cost may not change. }
    procedure EnsureBidiLayout(APPI: Integer);
    { The x of caret boundary AIndex measured INSIDE run ARun. Only meaningful for
      ARun.First <= AIndex <= ARun.Last. }
    function BidiRunEdgeX(ARun, AIndex: Integer): Integer;
    // The run the live caret currently binds to (see FCaretAfterPrev). -1 when there is none.
    function BidiCaretRun: Integer;
    // The run immediately to the left (ADir<0) or right (ADir>0) of ARun on screen; -1 at the end.
    function BidiNeighbourRun(ARun, ADir: Integer): Integer;
    { Move the caret ONE GLYPH in the direction pressed (ADir: -1 left, +1 right) and set
      the affinity the move implies. False when there is nowhere further to go. }
    function MoveCaretVisual(ADir, APPI: Integer): Boolean;
    { Park FCaretAfterPrev at its default -- the caret stands against the character BEFORE
      it. Called by the navigations that move the caret without choosing a glyph for it to
      stand against: a programmatic SelStart or CaretPos, a word jump, End, collapsing a
      selection onto one of its edges. The mouse and the arrow keys DO choose, and set it
      themselves. (Text mutations go through InvalidateWidthCache, which does this too.) }
    procedure DefaultCaretAffinity;
    // Scroll helpers
    procedure EnsureCaretVisible(APPI: Integer);
    procedure ClampScrollX(APPI: Integer);
    procedure SetTrailingArrow(AOn: Boolean);
    // Pin the Windows IME composition window to the on-screen caret
    procedure UpdateImeCaret;
    // Word-classifier helper (pure codepoint logic; no widget dependency)
    function IsWordCodepoint(const CP: string): Boolean;
  protected
    // Blinking caret (Task 10). FCaretVisible defaults True; the timer is created
    // lazily and started ONLY when HandleAllocated, so headless tests never blink
    // and the static-caret pixel tests stay deterministic. Protected so the
    // headless access subclass can reach FCaretVisible.
    FCaretVisible: Boolean;
    FBlinkTimer: TTimer;
    FBlinkElapsedMs: Integer;
    procedure EnsureBlinkTimer;
    procedure HandleBlink(Sender: TObject);
    procedure ResetCaretBlink;
    procedure DoEnter; override;
    procedure DoExit; override;
    { #156: a field that got wider shows its text from the start again, where it fits. }
    procedure Resize; override;
    function GetStyleTypeKey: string; override;
    procedure DoChange;
    { #335. The text has changed -- typed, pasted, deleted, written from code, read from a form.
      Runs first, before OnChange and the change handlers, and also while the form is read:
      the place for a descendant to bring state it derives from the text up to date (LCL's
      TCustomAbstractGroupedEdit.EditChange), so OnChange already sees it. Empty here. }
    procedure EditChange; virtual;
    { The one text writer. AByCode=True is a PROGRAMMATIC assignment (the published Text
      setter): the caret parks at the end and Modified comes back False. AByCode=False is a
      write that stands in for a keystroke, which only TTyMaskEdit needs -- it rebuilds the
      whole display string on every accepted character, and routing that through the
      programmatic path would clear the dirty flag on every keypress. }
    procedure SetTextInternal(const AValue: TCaption; AByCode: Boolean);
    { Virtual (#158): a descendant that keeps its text in a shape of its own -- the mask --
      takes each of these its own way, so none goes around it. }
    // Insert a full IME commit string (Qt: the un-truncated QInputMethodEvent.commitString).
    procedure HandleImeCommit(const ACommitUtf8: string); virtual;
    procedure SetSelText(const AValue: string); virtual;
    // Apply CharCase transform to an inserted UTF-8 fragment
    function ApplyCharCase(const AStr: string): string;
    { #158: the application's OnUTF8KeyPress and OnKeyPress for a typed key, as UTF8KeyPress
      raises them, without putting it in -- for a descendant that puts it in its own way.
      False when a handler took the key; a handler may also have changed it. }
    function AskTypedKey(var UTF8Key: TUTF8Char): Boolean;
    { #159: the text the field already holds, shown another way -- a number regrouped when the
      field takes or loses the focus. No change: no undo step, no OnChange, Modified left as it
      is. The caret parks at the end, as for Text :=. }
    procedure SetDisplayText(const AValue: TCaption);
    // Text measurement helpers (protected so headless access subclasses can call them --
    // the comment that claimed so had been sitting over a PRIVATE block).
    function TextStartX(APPI: Integer): Integer;
    procedure InvalidateWidthCache;
    function EffectiveFontSize(const S: TTyStyleSet): Integer;
    function MeasureCodepointWidths(APPI: Integer): TTyIntArray;
    { WHICH PATH the caret is currently coming from: the bidirectional run table, or the
      prefix sum. A diagnostic, and it has to exist, because pixels cannot answer it -- for
      text with a single run the two paths produce the SAME numbers, so a gate wedged
      permanently open is invisible in the output and shows up only in the cost (a
      TBidiTextLayout per text change, measured at ~3.3 ms against a ~23 us caret query).
      A mutation that forced the gate on passed every geometry guard in the suite until this
      existed. }
    function UsesBidiCaret(APPI: Integer): Boolean;
    // Trailing-widget hook: a subclass reserves RightReserve device-px at the RIGHT of the
    // text area (default 0 => plain edit, byte-identical) and paints its widget there via
    // PaintTrailing; TrailingZone returns the same rect (client px) for hit-testing.
    function RightReserve(APPI: Integer): Integer; virtual;
    { #369. Whether the RightReserve zone is the field's right inset itself. A drop zone holds
      its own room either side of its arrow (--field-drop-pad), so the text runs to it, as in a
      TTyComboBox. False (the default): the text stops one right padding short of the zone, as
      beside a bare button column (a spin pair, the calculator button) or an edit button's
      button. }
    function RightReserveIsInset: Boolean; virtual;
    { The text area's right inset: the right padding and RightReserve, or RightReserve alone
      when the zone is the inset (RightReserveIsInset). The paint, the scroll and the
      alignment all measure the text area with it; TextStartX is its left twin. }
    function TextRightInset(APPI: Integer): Integer;
    procedure PaintTrailing(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); virtual;
    function TrailingZone(APPI: Integer): TRect;
    { Whether TTyEdit shows the arrow while the pointer is over TrailingZone (#84). The zone
      holds a button or a slider, not text, so the I-beam would say the wrong thing there; the
      control's own cursor comes back when the pointer leaves the zone or the control. False for
      a descendant that manages the cursor over its widget itself (TTyFloatSpinEdit, whose spin
      buttons run the field's full height and keep their own arrow). }
    function TrailingShowsArrow: Boolean; virtual;
    { #334. The LEADING twin of the trailing hook: a subclass reserves LeftReserve device-px at
      the LEFT of the text area (default 0 => plain edit, byte-identical) and paints its widget
      there via PaintLeading; LeadingZone returns the same rect (client px). Everything that
      starts the text at the left padding -- caret, hit test, selection band, alignment,
      scrolling, the input method, the paint -- starts it LeftReserve further in. }
    function LeftReserve(APPI: Integer): Integer; virtual;
    { #369. The leading twin of RightReserveIsInset: the LeftReserve zone is the field's left
      inset itself, and the text starts where it ends (TextStartX), with no left padding. }
    function LeftReserveIsInset: Boolean; virtual;
    procedure PaintLeading(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); virtual;
    function LeadingZone(APPI: Integer): TRect;
    { #334. Whether client point (X, Y) is over a widget rather than over text: where the
      control's cursor gives way to ZoneCursor (when TrailingShowsArrow). The default is the
      trailing zone or the leading zone, whichever is reserved. }
    function PointInWidget(X, Y: Integer): Boolean; virtual;
    { #334. The cursor shown over a widget (PointInWidget). crArrow; a subclass whose widget
      has a cursor of its own (TTyEditButton.ButtonCursor) answers that. }
    function ZoneCursor: TCursor; virtual;
    { #334. A reserve changed while the text stays: the scroll is re-fitted to the new view,
      the caret kept in sight and the field repainted. Call it after anything that changes
      what LeftReserve or RightReserve answer. }
    procedure ReservesChanged;
    { #334. True from the start of DoEnter to the start of DoExit: the field has the focus for
      everything that lays the text out around it (the caret kept in view, a widget shown only
      while focused). }
    property InFocusVisit: Boolean read FFocusVisit;
    { #435. True while a change being reported (EditChange, OnChange) is a write from code --
      Text :=, a form being read -- and False for the user's edit: typing, paste, cut, undo.
      What sets Modified, readable by a descendant that answers the user's edits only. }
    property ChangeIsByCode: Boolean read FTextChangeByCode;
    { #334. True while the USER may not change the text -- typing, Backspace / Delete, cut,
      paste, undo / redo, the input method, the menu's editing items. ReadOnly by default; a
      subclass adds its own lock (TTyEditButton.DirectInput = False). Code still writes Text
      and SelText either way, as on a read-only edit. }
    function UserInputLocked: Boolean; virtual;
    // Filter text about to be inserted (typing / paste / IME). Default returns AText unchanged so
    // plain edits are byte-identical. Called at the single insertion chokepoints (InjectKey after
    // any selected text is deleted, and InjectStringAt), so a subclass sees the residual FText +
    // FCaret (the insert point) and can accept/reject/scrub (e.g. numeric-only). '' => insert nothing.
    function FilterInsert(const AText: string): string; virtual;
    // Insert a raw UTF-8 string at the caret (the bulk path paste/IME funnel through; protected so
    // a headless access subclass can drive it and so subclasses can insert programmatically).
    procedure InjectStringAt(const AStr: string);
    // Horizontal alignment offset (device px) added to the text/caret/selection
    // start under Alignment=taCenter/taRightJustify. Zero when left-aligned or
    // when the text overflows the view (scroll governs; alignment is moot).
    function AlignOffset(APPI: Integer): Integer;
    // Display text: masked when PasswordChar is set, otherwise FText
    function DisplayText: string;
    // Undo/redo state serialization (protected so headless access subclasses
    // can expose them; pure logic, no widget dependency beyond geometry resync).
    function CaptureState: string;
    procedure RestoreState(const S: string);
    procedure BeginUndoStep(AKind: Byte);
    procedure BreakCoalescing;
    // Word-boundary helpers (pure codepoint logic on FText; unit-testable like
    // TyScrollThumbRect). Protected so headless access subclasses can expose
    // them; they have no widget/paint dependency. Indices are codepoint counts.
    function NextWordBoundary(AIdx: Integer): Integer;
    function PrevWordBoundary(AIdx: Integer): Integer;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;
    // Qt6: install/tear down our own input-method commit interceptor on the native widget
    // (custom controls otherwise only get the TUTF8Char/String[7]-truncated commit). No-op off Qt.
    procedure InitializeWnd; override;
    procedure DestroyWnd; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    // Right-click: the user's PopupMenu wins if set, otherwise show the default themed
    // text-edit menu at the click point (ITEM 1).
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    // Clipboard virtual hooks (override in tests to avoid real clipboard)
    function ReadClipboardText: string; virtual;
    procedure WriteClipboardText(const S: string); virtual;
    { Caption IS Text, as on every LCL edit (TCustomEdit.RealGetText / RealSetText,
      customedit.inc:534-562): code that holds the edit as a TControl -- TTyUpDown's Associate
      when the edit does not publish Text, an action link -- reads and writes the string the
      user sees, not the invisible native caption. Programmatic, like a Text write. }
    function RealGetText: TCaption; override;
    procedure RealSetText(const AValue: TCaption); override;
    { TControl.ActionChange copies the action's Caption into Caption on every change of a
      linked action. With Caption routed to Text that would overwrite what the user typed;
      the edit keeps its text, as it did before Caption was routed. }
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    { True while ActionChange runs; RealSetText ignores the write then. Read by descendants
      that route Caption through a setter of their own (TTyCustomMaskEdit). }
    property InActionChange: Boolean read FInActionChange;
    { #192: a text input has no children to size, so 4.0 does not publish ChildSizing; a form saved
      by 3.x that sets it opens, and the value is read past (TTyRetiredPaths). }
    procedure ReadState(Reader: TReader); override;
  protected
    { #114: what AutoSize asks for -- see the body. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure InjectKey(const AChar: TUTF8Char);
    { VIRTUAL, and it matters: these are the erase counterparts of InjectKey, and unlike it
      they splice FText directly instead of passing through FilterInsert -- so a descendant
      that rewrites the whole string (TTyMaskEdit) had no seam here and these two removed a
      raw character from its display, mask literals and placeholders included. Same hole the
      paste path had before FilterInsert existed; found by a guard, not by a user. }
    procedure InjectBackspace; virtual;
    procedure InjectDelete; virtual;
    // Selection API
    function HasSelection: Boolean;
    procedure SelectAll;
    { BREAKING, and deliberately so. This used to COLLAPSE the selection (drop the
      highlight, leave the text); LCL's and Delphi's TCustomEdit.ClearSelection DELETE the
      selected text. Under one name, two opposite meanings -- and the silent direction was
      the dangerous one: code ported from Lazarus called ClearSelection to remove what the
      user had selected, the text stayed, and nothing said so.

      Nothing inside this library called it (grep: every other ClearSelection hit is a
      list/tree/grid deselecting ROWS, which is a different and correct meaning), so the
      change breaks only callers who relied on the collapse. CollapseSelection below is
      that behaviour, kept and named. }
    procedure ClearSelection; virtual;
    { Drop the highlight without touching the text -- what ClearSelection used to do. }
    procedure CollapseSelection;
    { Empty the control. One line, but the one LCL name for it -- `Ed.Clear` is what
      ported code writes, and `Text := ''` is what it had to be rewritten to. }
    procedure Clear; virtual;
    // Mouse hit test
    function CaretIndexAtX(AX: Integer): Integer; overload;
    { The same, also reporting which side of the boundary the click landed on -- which run
      the user aimed at. Only the pair says where the caret goes: at a direction boundary
      the index alone is two different places on screen. }
    function CaretIndexAtX(AX: Integer; out AAfterPrev: Boolean): Integer; overload;
    // Clipboard API
    procedure CopyToClipboard;
    procedure CutToClipboard; virtual;
    procedure PasteFromClipboard; virtual;
    // Rendering helpers (public for headless tests)
    function CaretPixelXAt(ACaretIndex, APPI: Integer): Integer;
    { Where the caret for ACaretIndex is DRAWN, device px in control coordinates before
      the horizontal scroll and the alignment offset are applied -- the same origin
      CaretPixelXAt has always used.

      AAfterPrev is the caret's AFFINITY, and it exists because a codepoint index does not
      have one screen position once the text is bidirectional. In "ab<2 hebrew letters>cd"
      the boundary at index 2 is both "after the b" and "before the first Hebrew letter",
      and those are the two opposite ends of the Hebrew run. True picks the side of the
      character BEFORE the caret (where typing left it), False the side of the character
      AFTER it. For text with no right-to-left run in it the two answers are identical and
      this is exactly CaretPixelXAt. }
    function CaretDrawXAt(ACaretIndex, APPI: Integer; AAfterPrev: Boolean): Integer;
    { Where the LIVE caret is drawn: CaretDrawXAt for CaretPos, resolved with the affinity
      the last caret movement left behind. This -- not CaretPixelXAt -- is what the
      renderer, the scroller and the IME follow, because they follow the caret the user
      can see. }
    function CaretDrawX(APPI: Integer): Integer;
    // Undo/redo API
    procedure Undo;
    procedure Redo;
    function CanUndo: Boolean;
    { #156: not on a read-only edit, as LCL's TCustomEdit.EditingDone. }
    procedure EditingDone; override;
    function CanRedo: Boolean;
    // --- ITyTextEditActions: the seam the shared default context menu drives (thin
    // delegates to the public API above; see tyControls.TextMenu). ---
    function TeControl: TControl;
    function TeController: TTyCustomStyleController;
    procedure TeUndo;
    procedure TeRedo;
    procedure TeCut;
    procedure TeCopy;
    procedure TePaste;
    procedure TeSelectAll;
    function TeCanUndo: Boolean;
    function TeCanRedo: Boolean;
    function TeHasSelection: Boolean;
    function TeCanPaste: Boolean;
    function TeHasText: Boolean;
    { Virtual (#159): a subclass whose editor can be locked another way says so to the menu. }
    function TeIsReadOnly: Boolean; virtual;
    // --- ITyImeEditable: the seam the macOS IME handler drives during CJK composition (thin
    // delegates to members below; see tyControls.CocoaWS / tyControls.TextMenu). ---
    function  ImeTargetControl: TWinControl;
    function  ImeIsReadOnly: Boolean;
    function  ImeCaretBoundClient: TRect;
    function  ImeCaretIndex: Integer;
    procedure ImeSessionBegin; virtual;
    procedure ImeSessionEnd; virtual;
    procedure ImeReplace(AStart, ALen: Integer; const AText: string); virtual;
    {$IFDEF LCLCocoa}
    // macOS: answer LCL-Cocoa's handle-creation query (LM_IM_COMPOSITION) with our IME handler so the
    // control gets the IME-capable native view whose candidate window follows the caret.
    procedure CocoaImComposition(var Message: TLMessage); message LM_IM_COMPOSITION;
    {$ENDIF}
    { Multicast OnChange, LCL's stdctrls.pp:853-855. The single OnChange property belongs to
      the application; a validator, a dirty-tracker or a live preview living inside the
      library (or a framework layer above it) has to be able to observe the same edit without
      taking that slot away, and two such observers have to be able to coexist. }
    procedure AddHandlerOnChange(const AnOnChangeEvent: TNotifyEvent; AsFirst: Boolean = False);
    procedure RemoveHandlerOnChange(const AnOnChangeEvent: TNotifyEvent);
    procedure RemoveAllHandlersOfObject(AnObject: TObject); override;
    { Caret index in CODEPOINTS. LCL's TCustomEdit.CaretPos is a TPoint because the same
      class also backs a memo; a single-line edit has no second axis, so this deliberately
      differs -- and differs LOUDLY, since Integer and TPoint share no assignment. (The same
      call was made on the sibling TTySpinEdit; the two now read alike.) The line/column form
      that a multi-line control really needs lives on TTyMemo as CaretLine / CaretCol. }
    property CaretPos: Integer read FCaret write SetCaretPos;
    // Scroll offset (device px, >= 0) — read-only for tests
    property ScrollX: Integer read FScrollX;
    // Selection accessors (runtime; mirror native TCustomEdit's public Sel*).
    // SelStart = min(anchor,caret); SelLength = |caret-anchor|; SelText = the
    // selected substring. Writing SelStart collapses the selection there;
    // writing SelLength extends the caret from SelStart; writing SelText
    // replaces the current selection (single OnChange).
    property SelStart: Integer read GetSelStart write SetSelStart;
    property SelLength: Integer read GetSelLength write SetSelLength;
    property SelText: string read GetSelText write SetSelText;
    { Dirty flag, LCL's TCustomEdit.Modified (stdctrls.pp:867). True once the USER has changed
      the text -- typed, deleted, pasted, cut, undone; False again after a programmatic
      `Text := ...`. That split is the whole point and is the one thing an application cannot
      rebuild from OnChange, because OnChange fires for both. Host code drives enable-Save and
      prompt-on-close off it. Not published: it is run-time state, not a design value. }
    property Modified: Boolean read FModified write FModified;
    { LCL's latch (stdctrls.pp:839): set once AutoSelect has fired for this focus visit so the
      first click inside an already-focused edit does not re-select. Cleared on focus loss. }
    property AutoSelected: Boolean read FAutoSelected write FAutoSelected;
    { The constructor turns this on (an edit is always a tab stop); declaring the default
      to match is what makes the OPT-OUT work — against the inherited `default False` a
      designer's TabStop=False equals the declared default, is never written to the .lfm,
      and the constructor's True silently wins again at run time. }
    property TabStop default True;
    property Text: TCaption read FText write SetText;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    property MaxLength: Integer read FMaxLength write SetMaxLength default 0;
    { The masking character, as a UTF-8 STRING rather than LCL's Char (stdctrls.pp:870) --
      deliberately wider, because the character people actually want is '●' (U+25CF), which
      does not fit in a Char. '' turns masking off.

      #0 is accepted and means '' , because LCL's "off" value IS #0 and `Ed.PasswordChar := #0`
      compiles here (Char converts to string). It used to build a one-character string holding
      NUL, so the field went on masking -- with a glyph nobody can see -- exactly when the
      ported code was asking for plain text. Same for ' ' , which is LCL's emNone. }
    property PasswordChar: string read FPasswordChar write SetPasswordChar;
    { How the text is echoed, LCL's TCustomEdit.EchoMode (stdctrls.pp:863). emNormal shows the
      text, emPassword masks it, emNone shows NOTHING at all -- and emNone had no equivalent
      here at any spelling. Coupled to PasswordChar in both directions exactly as LCL couples
      them (include/customedit.inc:374-387 and 408-424), so setting either keeps the other
      truthful and a form can be written against whichever one it already uses. }
    property EchoMode: TEchoMode read FEchoMode write SetEchoMode default emNormal;
    { When True (the default, as on TEdit -- stdctrls.pp:865) the selection band is not painted
      while the control is unfocused; the selection itself survives. Without it a form with
      three edits paints three "active-looking" selections at once. TTyMemo has had this since
      it shipped; only the Edit was missing it. }
    property HideSelection: Boolean read FHideSelection write SetHideSelection default True;
    property TextHint: TCaption read FTextHint write SetTextHint;
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    property CharCase: TEditCharCase read FCharCase write SetCharCase default ecNormal;
    property NumbersOnly: Boolean read FNumbersOnly write FNumbersOnly default False;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  protected
    { Select the whole text when the control gains focus from the KEYBOARD (Tab/Enter), and on
      the first left click of that focus visit -- LCL's TEdit default (stdctrls.pp:838), and
      what makes "tab in, type the new value" work without an OnEnter handler on every edit. }
    property AutoSelect: Boolean read FAutoSelect write FAutoSelect default True;
  published
    { #108: TControl publishes Cursor and a redeclaration cannot unpublish it, so it is redeclared
      here with the value the constructor sets -- the designer can then store the other ones,
      and a descendant gets the clause too. }
    property Cursor default crIBeam;
  end;

  { TTyEdit publishes TTyCustomEdit's properties; everything lives in TTyCustomEdit. }
  TTyEdit = class(TTyCustomEdit)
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
    property PasswordChar;
    property EchoMode;
    property HideSelection;
    property AutoSelect;
    property TextHint;
    property Alignment;
    property CharCase;
    property NumbersOnly;
    property Align;
    property Anchors;
    property OnChange;
  end;

{ THE trailing-widget zone -- the strip an edit reserves at its right for a drop chevron, a
  spin pair, an open button. ONE function, because there were two: the paint path built the
  rect from the padded content box and the hit test built it again from ClientWidth. They
  agreed, but only because nobody had touched either in a while.

  It is FLUSH to the field's right edge. That is not a preference, it is what the rest of the
  library already does: TTyComboBox, TTyCascader, TTyTreeSelect and TTySpinEdit all hang their
  button zone on the frame (Rect(R.Right - BtnW, .., R.Right)). Only the controls built on this
  seam measured from the PADDED box, so they carried Padding.Right on top of the zone's own
  centring and sat that much further in -- a TTyComboEdit's chevron 7px from the border where a
  TTyComboBox's is 3, and TTyCalcEdit / TTyFloatSpinEdit further still.

  Vertical padding is kept: it does not move a centred glyph (the two pads are equal), and
  dropping it would let a widget draw over the frame. }
function TyTrailingZone(const ABox: TRect; AReserve, APadTop, APadBottom: Integer): TRect;
{ #334. The same strip at the LEFT edge, for the leading hook: flush to the field's left edge. }
function TyLeadingZone(const ABox: TRect; AReserve, APadTop, APadBottom: Integer): TRect;

{ How far in from the control's edge a field's frame reaches: its border, or its focus ring when
  that reaches further -- DrawFrame strokes the ring INSIDE the bounds, OutlineOffset in and
  OutlineWidth wide. A button inside the field (a spin half, an edit button) fills no further
  out than this, so it never covers the frame. TyFieldFrameInset is in logical px (for corner
  radii), TyFieldFrameInsetPx in device px, scaled piece by piece the way DrawFrame scales
  them. (Were TySpinFrameInset / TySpinFrameInsetPx, which now call these.) }
function TyFieldFrameInset(const AFieldStyle: TTyStyleSet): Integer;
function TyFieldFrameInsetPx(APainter: TTyPainter; const AFieldStyle: TTyStyleSet): Integer;
{ #334. AFieldStyle as DrawFrame draws it: a render-style preset (classic's inset3d well)
  expanded into the border it stands for, and the corners that frame has. }
function TyFrameStyle(const AFieldStyle: TTyStyleSet; out ACorners: TTyCorners): TTyStyleSet;
{ #334. TyButton's style for AStates as a button inside a field draws it: a theme that shows the
  disabled state only as an opacity has it applied to the fill and the ink. }
function TyFieldButtonStyle(AController: TTyCustomStyleController;
  const AStates: TTyStateSet): TTyStyleSet;
{ Fill a button that sits inside a field with TyButton's background for AStates, and return the
  ink TyButton gives its content in those states. The fill is clipped to AInner, the field inside
  its frame (TyFieldFrameInsetPx), and rounded only where it meets one of the field's own rounded
  corners -- a square fill there would poke through the rounding. The look of TTySpinButtons'
  hover / pressed halves (#334: shared with the edit button). }
function TyFillFieldButton(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AButton, AInner: TRect; const AFieldStyle: TTyStyleSet;
  const AStates: TTyStateSet): TTyColor;

implementation

function TyTrailingZone(const ABox: TRect; AReserve, APadTop, APadBottom: Integer): TRect;
begin
  if AReserve <= 0 then Exit(Rect(0, 0, 0, 0));
  Result := Rect(ABox.Right - AReserve, ABox.Top + APadTop,
                 ABox.Right, ABox.Bottom - APadBottom);
end;

function TyLeadingZone(const ABox: TRect; AReserve, APadTop, APadBottom: Integer): TRect;
begin
  if AReserve <= 0 then Exit(Rect(0, 0, 0, 0));
  Result := Rect(ABox.Left, ABox.Top + APadTop,
                 ABox.Left + AReserve, ABox.Bottom - APadBottom);
end;

{ A render-style preset gives a 2 px border the style itself does not state, and square
  corners. Without this a button inside a classic field filled straight over the sunken frame
  (#334), and so did a spin button's hover. }
function TyFrameStyle(const AFieldStyle: TTyStyleSet; out ACorners: TTyCorners): TTyStyleSet;
begin
  Result := AFieldStyle;
  ACorners := TyEffectiveCorners(Result);
  TyApplyRenderStyle(Result, ACorners);
end;

function TyFieldFrameInset(const AFieldStyle: TTyStyleSet): Integer;
var
  ring: Integer;
  s: TTyStyleSet;
  c: TTyCorners;
begin
  s := TyFrameStyle(AFieldStyle, c);
  Result := s.BorderWidth;
  if (tpOutline in s.Present) and (s.OutlineWidth > 0) then
  begin
    ring := s.OutlineOffset + s.OutlineWidth;
    if ring > Result then Result := ring;
  end;
  if Result < 0 then Result := 0;
end;

function TyFieldFrameInsetPx(APainter: TTyPainter; const AFieldStyle: TTyStyleSet): Integer;
var
  ring: Integer;
  s: TTyStyleSet;
  c: TTyCorners;
begin
  s := TyFrameStyle(AFieldStyle, c);
  Result := APainter.Scale(s.BorderWidth);
  if (tpOutline in s.Present) and (s.OutlineWidth > 0) then
  begin
    ring := APainter.Scale(s.OutlineOffset) + APainter.Scale(s.OutlineWidth);
    if ring > Result then Result := ring;
  end;
  if Result < 0 then Result := 0;
end;

function TyFieldButtonStyle(AController: TTyCustomStyleController;
  const AStates: TTyStateSet): TTyStyleSet;

  function Faded(AColor: TTyColor; AOpacity: Single): TTyColor;
  var
    a: Integer;
  begin
    a := Round(((AColor shr 24) and $FF) * AOpacity);
    if a < 0 then a := 0;
    if a > 255 then a := 255;
    Result := (AColor and $00FFFFFF) or (TTyColor(a) shl 24);
  end;

begin
  Result := AController.Model.ResolveStyle('TyButton', '', AStates);
  { A theme that draws a disabled button by fading the whole of it (opacity) says nothing else
    about the disabled state: the fill and the ink take the fade here, as the button would. }
  if (tpOpacity in Result.Present) and (Result.Opacity < 1) then
  begin
    Result.TextColor := Faded(Result.TextColor, Result.Opacity);
    if Result.Background.Kind = tfkSolid then
      Result.Background.Color := Faded(Result.Background.Color, Result.Opacity);
  end;
end;

function TyFillFieldButton(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AButton, AInner: TRect; const AFieldStyle: TTyStyleSet;
  const AStates: TTyStateSet): TTyColor;
var
  hs: TTyStyleSet;
  fillR: TRect;
  c, fc: TTyCorners;
  inset: Integer;
begin
  hs := TyFieldButtonStyle(AController, AStates);
  Result := hs.TextColor;
  if not IntersectRect(fillR, AButton, AInner) then Exit;
  { Square everywhere but where the fill meets the field's own outer corner (square all round
    in a render-style well). }
  TyFrameStyle(AFieldStyle, c);
  inset := TyFieldFrameInset(AFieldStyle);
  fc := TyCorners(0, 0, 0, 0);
  if fillR.Right >= AInner.Right then
  begin
    if fillR.Top <= AInner.Top then fc.TR := c.TR - inset;
    if fillR.Bottom >= AInner.Bottom then fc.BR := c.BR - inset;
  end;
  if fillR.Left <= AInner.Left then
  begin
    if fillR.Top <= AInner.Top then fc.TL := c.TL - inset;
    if fillR.Bottom >= AInner.Bottom then fc.BL := c.BL - inset;
  end;
  if fc.TL < 0 then fc.TL := 0;
  if fc.TR < 0 then fc.TR := 0;
  if fc.BR < 0 then fc.BR := 0;
  if fc.BL < 0 then fc.BL := 0;
  APainter.FillBackground(fillR, hs.Background, fc);
end;

procedure TTyCustomEdit.ReadState(Reader: TReader);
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

constructor TTyCustomEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFitsToStyle := True;   // AutoSize follows the theme (#114)
  { Not csSetCaption: with Caption routed to Text (RealGetText), LCL's SetName would write a
    fresh edit's Name into its text the first time it is named -- TEdit does, this control
    never did, and a form that names its fields in code would suddenly show the names. }
  ControlStyle := ControlStyle - [csSetCaption];
  TabStop := True;
  Cursor := crIBeam;
  Width := 140;
  Height := TyDensityHeight(ActiveController, 28);
  FText := '';
  FCaret := 0;
  FCaretAfterPrev := True;     // an insertion point stands after what was written
  FSelAnchor := 0;
  FClickCount := 0;
  FLastClickTick := 0;
  FTextMenu := nil;            // lazily built on first right-click
  FScrollX := 0;
  FWidthCacheValid := False;
  FBidiGateValid := False;
  FMeasureBmp := nil;
  FUndoStack := TTyUndoStack.Create;
  FSuspendUndo := False;
  {$IFDEF LCLCocoa}
  // Create BEFORE the handle exists: LCL-Cocoa queries LM_IM_COMPOSITION inside CreateHandle. Self is
  // passed as ITyImeEditable; the handler holds it as a COM field whose _AddRef is a no-op (no cycle).
  FCocoaIme := TyCocoaNewImeHandler(Self);
  {$ENDIF}
  FCaretVisible := True;       // solid caret until a real timer toggles it
  FBlinkTimer := nil;          // lazy: created only when HandleAllocated
  FBlinkElapsedMs := 0;
  FEchoMode := emNormal;
  FHideSelection := True;      // TEdit default: no selection band while unfocused
  FAutoSelect := True;         // TEdit default: tab in and the value is selected
  FAutoSelected := False;
  FModified := False;
  { Announce what this is to assistive technology. A self-drawn control has NO native peer for
    a screen reader to fall back on, so without this the whole text-input family reads as an
    unidentified custom control. LCL does the same one line in TCustomEdit.Create
    (include/customedit.inc:87). }
  AccessibleRole := larTextEditorSingleline;
end;

procedure TTyCustomEdit.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
begin
  { One line of the font plus the padding, as LCL's TEdit: the width stays the form's. No
    inherited -- TWinControl would size the control to its child controls. }
  S := CurrentStyle;
  PreferredWidth := 0;
  PreferredHeight := TyFieldPreferredHeight(S, ResolveFontSize(S), Font.PixelsPerInch);
end;

destructor TTyCustomEdit.Destroy;
begin
  // The default context menu holds only an interface reference back to Self (no strong
  // ref -- TComponent interface calls do not reference-count), so freeing it here, before
  // the text engine, is safe and touches nothing the teardown below depends on.
  FreeAndNil(FTextMenu);
  {$IFDEF LCLCocoa}
  FreeAndNil(FCocoaIme);   // macOS IME handler (no strong refs back to Self)
  {$ENDIF}
  // Free the timer first so its OnTimer callback can never fire mid-teardown
  // (mirrors TTyButton.Destroy). It is owned by Self but we free it explicitly.
  FreeAndNil(FBlinkTimer);
  TyImeUninstall(FImeHook);   // in case DestroyWnd never ran (Qt-only; no-op elsewhere)

  { THE TEXT ENGINE MUST OUTLIVE `inherited Destroy`, and this order is load-bearing.

    `inherited Destroy` is not a passive teardown: TWinControl.Destroy calls RemoveFocus,
    which -- if this edit currently holds focus -- drives DefocusControl -> SetActiveControl
    -> the widgetset's SetFocus, and the WM_KILLFOCUS that comes back is dispatched
    SYNCHRONOUSLY into CM_EXIT -> DoExit -> OnExit. So arbitrary code runs INSIDE
    `inherited Destroy`, on this object, and it is perfectly ordinary code: TTyNumericEdit
    reformats the field on blur, and an application's OnExit handler that commits with
    `Edit.Text := ...` is the most obvious thing anyone would write.

    That write re-enters SetTextInternal -> BeginUndoStep -> FUndoStack.Push. When these
    fields were freed ABOVE the inherited call it was a use-after-free: EAccessViolation,
    raised inside the widgetset's WindowProc, so it never propagates back to whoever called
    Free -- LCL's Application.HandleException catches it and shows a MODAL error dialog.
    In a GUI the user gets an access-violation box on closing a form; in a console/test run
    there is nobody to dismiss it and the process waits on ShowModal forever, CPU flat.
    That is the "TTyCurrencyEdit hangs on a click" report: the click was innocent, the
    control was simply the first one whose blur-reformat CHANGES the string (its currency
    symbol makes the display differ from the raw form even at the default value 0, where
    plain TTyNumericEdit's SetTextInternal short-circuits on `FText = AValue` and never
    reaches the freed stack).

    Freeing AFTER the inherited call is safe: the instance memory is not released until the
    outermost destructor returns, so Self is fully valid here, and by this point the handle
    is gone and the control is unparented -- nothing can call in again. FreeAndNil, not
    Free: FMeasureBmp is lazily rebuilt behind `if FMeasureBmp = nil`, so a dangling
    non-nil pointer there would be used as if it were live. }
  inherited Destroy;

  FreeAndNil(FUndoStack);
  FreeAndNil(FMeasureBmp);
  FreeAndNil(FOnChangeHandlers);
end;

// ---- Multicast OnChange (LCL customedit.inc:91-97) ----

procedure TTyCustomEdit.AddHandlerOnChange(const AnOnChangeEvent: TNotifyEvent;
  AsFirst: Boolean = False);
begin
  if FOnChangeHandlers = nil then FOnChangeHandlers := TMethodList.Create;
  FOnChangeHandlers.Add(TMethod(AnOnChangeEvent), not AsFirst);
end;

procedure TTyCustomEdit.RemoveHandlerOnChange(const AnOnChangeEvent: TNotifyEvent);
begin
  if FOnChangeHandlers <> nil then
    FOnChangeHandlers.Remove(TMethod(AnOnChangeEvent));
end;

procedure TTyCustomEdit.RemoveAllHandlersOfObject(AnObject: TObject);
begin
  inherited RemoveAllHandlersOfObject(AnObject);
  { An observer that is being freed must not stay in the list -- otherwise the next edit
    calls a method on a dead object. LCL overrides this for the same reason. }
  if FOnChangeHandlers <> nil then
    FOnChangeHandlers.RemoveAllMethodsOfObject(AnObject);
end;

// ---- Blinking caret (Task 10) ----

procedure TTyCustomEdit.EnsureBlinkTimer;
begin
  if FBlinkTimer = nil then
  begin
    FBlinkTimer := TTimer.Create(Self);
    FBlinkTimer.Enabled := False;
    FBlinkTimer.Interval := 530;
    FBlinkTimer.OnTimer := @HandleBlink;
  end;
end;

procedure TTyCustomEdit.HandleBlink(Sender: TObject);
begin
  Inc(FBlinkElapsedMs, FBlinkTimer.Interval);
  FCaretVisible := TyCaretVisible(FBlinkElapsedMs, FBlinkTimer.Interval);
  Invalidate;
end;

procedure TTyCustomEdit.ResetCaretBlink;
begin
  FCaretVisible := True;
  FBlinkElapsedMs := 0;
end;

procedure TTyCustomEdit.DoEnter;
begin
  FFocusVisit := True;
  inherited DoEnter;
  { AutoSelect on KEYBOARD focus only -- csLButtonDown is LCL's own test for "this focus came
    from a click" (include/customedit.inc:634), and a click has to be allowed to place the
    caret where it landed. The click case is handled once, in MouseUp. }
  if FAutoSelect and not (csLButtonDown in ControlState) then
  begin
    SelectAll;
    if SelText = FText then FAutoSelected := True;
  end;
  ResetCaretBlink;
  if HandleAllocated then
  begin
    EnsureBlinkTimer;
    FBlinkTimer.Enabled := True;
  end;
  UpdateImeCaret;   // anchor the IME to the caret as soon as we gain focus
  TyImeSetFocus(FImeHook, True);   // GTK2: start our IM context composing (no-op elsewhere)
end;

procedure TTyCustomEdit.DoExit;
begin
  FFocusVisit := False;
  inherited DoExit;
  FAutoSelected := False;   // the next focus visit gets its own auto-select (LCL does this too)
  TyImeSetFocus(FImeHook, False);   // GTK2: stop our IM context composing (no-op elsewhere)
  if FBlinkTimer <> nil then FBlinkTimer.Enabled := False;
  FCaretVisible := True;
  Invalidate;
end;

procedure TTyCustomEdit.EditingDone;
begin
  { #334: nor while the user may not edit the text another way (an edit button's DirectInput =
    False), as LCL's edit button, whose inner edit is read-only then. }
  if not UserInputLocked then inherited EditingDone;
end;

procedure TTyCustomEdit.Resize;
begin
  inherited Resize;
  ClampScrollX(Font.PixelsPerInch);
end;

function TTyCustomEdit.GetStyleTypeKey: string;
begin
  Result := 'TyEdit';
end;

// ---- Change notification ----

procedure TTyCustomEdit.EditChange;
begin
  // default: nothing derives from the text
end;

procedure TTyCustomEdit.DoChange;
begin
  EditChange;   // #335: before anything that reports the change
  // Suppressed while a composite op (InjectKey-over-selection, Cut, Paste) runs
  // its inner mutators under FSuspendUndo: the inner DeleteSelection /
  // InjectStringAt must NOT fire OnChange — the composite op fires it once at the
  // end. (FSuspendUndo gates undo-pushes for the same composite ops; OnChange
  // reuses the same "inside a composite" signal so it fires exactly once.)
  if FSuspendUndo then Exit;
  { #145: not while the form is read or torn down, as LCL's TextChanged asks
    (customedit.inc:614): the Text a form file holds, a numeric edit reformatting on the blur
    its destruction causes, a mask's SpaceChar fired OnChange and marked the edit Modified. }
  if ComponentState * [csLoading, csDestroying] <> [] then Exit;
  { Dirty-flag bookkeeping sits HERE, at the one point every completed edit passes through, and
    reads the by-code flag exactly as LCL's Change does (include/customedit.inc:613-616). Inside
    a composite op the inner mutators exit above, so a paste-over-selection dirties once. }
  if not FTextChangeByCode then
    FModified := True;
  if Assigned(FOnChange) then
    FOnChange(Self);
  if FOnChangeHandlers <> nil then
    FOnChangeHandlers.CallNotifyEvents(Self);
end;

// ---- Undo/redo machinery ----

function TTyCustomEdit.CaptureState: string;
begin
  // header: caret<TAB>anchor<LF>  then verbatim text
  Result := IntToStr(FCaret) + #9 + IntToStr(FSelAnchor) + #10 + FText;
end;

procedure TTyCustomEdit.RestoreState(const S: string);
var
  NL, TabPos: Integer;
  Header, CaretStr, AnchorStr: string;
  Len: Integer;
  APPI: Integer;
begin
  NL := Pos(#10, S);
  if NL = 0 then Exit;  // malformed; ignore
  Header := Copy(S, 1, NL - 1);
  FText := Copy(S, NL + 1, Length(S) - NL);
  TabPos := Pos(#9, Header);
  if TabPos > 0 then
  begin
    CaretStr := Copy(Header, 1, TabPos - 1);
    AnchorStr := Copy(Header, TabPos + 1, Length(Header) - TabPos);
  end
  else
  begin
    CaretStr := Header;
    AnchorStr := Header;
  end;
  FCaret := StrToIntDef(CaretStr, 0);
  FSelAnchor := StrToIntDef(AnchorStr, FCaret);
  // Clamp to current text bounds
  Len := UTF8Length(FText);
  if FCaret < 0 then FCaret := 0;
  if FCaret > Len then FCaret := Len;
  if FSelAnchor < 0 then FSelAnchor := 0;
  if FSelAnchor > Len then FSelAnchor := Len;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  Invalidate;
  DoChange;
end;

procedure TTyCustomEdit.BeginUndoStep(AKind: Byte);
begin
  if FSuspendUndo then Exit;
  FUndoStack.Push(CaptureState, AKind);
end;

procedure TTyCustomEdit.BreakCoalescing;
begin
  { Undo bookkeeping ONLY. It is tempting to default the caret's affinity here too -- every
    caret navigation passes through it -- but the visual arrow walk needs to read the
    affinity it is about to replace, and this runs before it. The default lives in
    InvalidateWidthCache (every text mutation) and at the handful of navigations that move
    the caret without deciding which glyph it stands against. }
  FUndoStack.BreakCoalescing;
end;

procedure TTyCustomEdit.Undo;
begin
  if not IsEnabled then Exit;
  if FUndoStack.CanUndo then
    RestoreState(FUndoStack.Undo(CaptureState));
end;

procedure TTyCustomEdit.Redo;
begin
  if not IsEnabled then Exit;
  if FUndoStack.CanRedo then
    RestoreState(FUndoStack.Redo(CaptureState));
end;

function TTyCustomEdit.CanUndo: Boolean;
begin
  Result := FUndoStack.CanUndo;
end;

function TTyCustomEdit.CanRedo: Boolean;
begin
  Result := FUndoStack.CanRedo;
end;

// ---- ITyTextEditActions (default context-menu seam) ----

function TTyCustomEdit.TeControl: TControl;             begin Result := Self; end;
function TTyCustomEdit.TeController: TTyCustomStyleController; begin Result := ActiveController; end;
procedure TTyCustomEdit.TeUndo;                          begin Undo; end;
procedure TTyCustomEdit.TeRedo;                          begin Redo; end;
procedure TTyCustomEdit.TeCut;                           begin CutToClipboard; end;
procedure TTyCustomEdit.TeCopy;                          begin CopyToClipboard; end;
procedure TTyCustomEdit.TePaste;                         begin PasteFromClipboard; end;
procedure TTyCustomEdit.TeSelectAll;                     begin SelectAll; end;
function TTyCustomEdit.TeCanUndo: Boolean;               begin Result := CanUndo; end;
function TTyCustomEdit.TeCanRedo: Boolean;               begin Result := CanRedo; end;
{ #156: a password's selection is not offered to Cut or Copy, which do nothing with it. }
function TTyCustomEdit.TeHasSelection: Boolean;          begin Result := HasSelection and (FPasswordChar = ''); end;
// Route through the virtual ReadClipboardText so headless tests can stub the clipboard;
// production reads Clipboard.AsText (consistent with TyClipboardHasText).
function TTyCustomEdit.TeCanPaste: Boolean;              begin Result := ReadClipboardText <> ''; end;
function TTyCustomEdit.TeHasText: Boolean;               begin Result := UTF8Length(FText) > 0; end;
function TTyCustomEdit.TeIsReadOnly: Boolean;            begin Result := UserInputLocked; end;

// ---- ITyImeEditable (macOS IME composition seam; see tyControls.CocoaWS) ----

function  TTyCustomEdit.ImeTargetControl: TWinControl;   begin Result := Self; end;
function  TTyCustomEdit.ImeIsReadOnly: Boolean;          begin Result := UserInputLocked or (not IsEnabled); end;
function  TTyCustomEdit.ImeCaretBoundClient: TRect;      begin Result := GetImeCaretRect; end;
function  TTyCustomEdit.ImeCaretIndex: Integer;          begin Result := SelStart; end;
// Bracket the WHOLE composition in one undo step (mirrors HandleImeCommit): BeginUndoStep captures the
// pre-composition text, FSuspendUndo then swallows every per-keystroke push + OnChange until End fires.
procedure TTyCustomEdit.ImeSessionBegin;
begin
  BeginUndoStep(uskTyping);
  FSuspendUndo := True;
  // Composition REPLACES the current selection. Cocoa won't tell us to (its selectedRange is the IME's,
  // not our control's), so delete it here before the first intermediate text lands at the caret.
  if HasSelection then DeleteSelection;
end;
procedure TTyCustomEdit.ImeSessionEnd;                   begin FSuspendUndo := False; DoChange; end;
procedure TTyCustomEdit.ImeReplace(AStart, ALen: Integer; const AText: string);
begin
  // Replace [AStart, AStart+ALen) with AText, reusing the same private mutators HandleImeCommit uses
  // (they self-filter + collapse the anchor). Runs under the session FSuspendUndo, so no extra steps.
  if ALen > 0 then
  begin
    SelStart := AStart;
    SelLength := ALen;
    DeleteSelection;
  end
  else
    CaretPos := AStart;
  if AText <> '' then InjectStringAt(AText);
end;

{$IFDEF LCLCocoa}
procedure TTyCustomEdit.CocoaImComposition(var Message: TLMessage);
begin
  // WParam 0 = IM_MESSAGE_WPARAM_GET_IME_HANDLER (LCL-Cocoa wants our ICocoaIMEControl); 1 = lookup-word (unused).
  if Message.WParam = 0 then Message.Result := PtrInt(FCocoaIme)
  else Message.Result := 0;
end;
{$ENDIF}

// ---- Selection read helpers ----

function TTyCustomEdit.HasSelection: Boolean;
begin
  Result := FCaret <> FSelAnchor;
end;

function TTyCustomEdit.GetSelStart: Integer;
begin
  if FCaret < FSelAnchor then
    Result := FCaret
  else
    Result := FSelAnchor;
end;

function TTyCustomEdit.GetSelLength: Integer;
begin
  Result := Abs(FCaret - FSelAnchor);
end;

function TTyCustomEdit.GetSelText: string;
begin
  Result := UTF8Copy(FText, SelStart + 1, SelLength);
end;

procedure TTyCustomEdit.SetSelStart(const AValue: Integer);
var
  V, Len: Integer;
begin
  Len := UTF8Length(FText);
  V := AValue;
  if V < 0 then V := 0;
  if V > Len then V := Len;
  // LCL semantics: setting SelStart moves the caret there and collapses the
  // selection (a subsequent SelLength write re-extends it).
  BreakCoalescing;
  FCaret := V;
  FSelAnchor := V;
  DefaultCaretAffinity;
  EnsureCaretVisible(Font.PixelsPerInch);
  ResetCaretBlink;
  Invalidate;
end;

procedure TTyCustomEdit.SetSelLength(const AValue: Integer);
var
  SS, V, Len: Integer;
begin
  Len := UTF8Length(FText);
  // Extend the selection from the current SelStart by AValue codepoints; the
  // anchor stays at SelStart, the caret moves to SelStart+AValue (clamped).
  SS := SelStart;
  V := AValue;
  if V < 0 then V := 0;
  if SS + V > Len then V := Len - SS;
  BreakCoalescing;
  FSelAnchor := SS;
  FCaret := SS + V;
  DefaultCaretAffinity;
  EnsureCaretVisible(Font.PixelsPerInch);
  ResetCaretBlink;
  Invalidate;
end;

procedure TTyCustomEdit.SetSelText(const AValue: string);
var
  TextBefore: string;
begin
  { #156: written on a read-only edit too, as LCL's: ReadOnly stops the user, not the program
    appending to a log. }
  TextBefore := FText;
  // Composite op: delete the current selection then insert AValue. Suppress the
  // inner ops' undo-steps + OnChange so the whole replace is one undo and fires
  // OnChange exactly once (mirrors InjectKey-over-selection / Paste).
  BeginUndoStep(uskPaste);
  FSuspendUndo := True;
  FSelTextByCode := True;
  try
    if HasSelection then
      DeleteSelection;
    if AValue <> '' then
      InjectStringAt(AValue);
  finally
    FSuspendUndo := False;
    FSelTextByCode := False;
  end;
  if FText <> TextBefore then
    DoChange;
end;

procedure TTyCustomEdit.SelectAll;
begin
  BreakCoalescing;
  FSelAnchor := 0;
  FCaret := UTF8Length(FText);
  DefaultCaretAffinity;
  EnsureCaretVisible(Font.PixelsPerInch);
  ResetCaretBlink;
  Invalidate;
end;

procedure TTyCustomEdit.Clear;
begin
  Text := '';
end;

procedure TTyCustomEdit.ClearSelection;
begin
  { Deletes, as LCL does. DeleteSelection already exists and carries the undo step, the
    caret move and the change notification, so this is a rename of intent, not a second
    implementation. }
  if HasSelection then
    DeleteSelection
  else
    CollapseSelection;
end;

procedure TTyCustomEdit.CollapseSelection;
begin
  BreakCoalescing;
  FSelAnchor := FCaret;
  ResetCaretBlink;
  Invalidate;
end;

// ---- Internal mutators ----

procedure TTyCustomEdit.DeleteSelection;
var
  SS, SL: Integer;
  Before, After: string;
  APPI: Integer;
begin
  if not HasSelection then Exit;
  BeginUndoStep(uskDelete);
  SS := SelStart;
  SL := SelLength;
  Before := UTF8Copy(FText, 1, SS);
  After  := UTF8Copy(FText, SS + SL + 1, UTF8Length(FText) - SS - SL);
  FText  := Before + After;
  FCaret := SS;
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  ResetCaretBlink;
  Invalidate;
  DoChange;
end;

procedure TTyCustomEdit.DeleteWordBackward;
var
  t, Len: Integer;
  Before, After: string;
  APPI: Integer;
begin
  if UserInputLocked then Exit;
  if FCaret = 0 then Exit;
  BeginUndoStep(uskDelete);
  Len := UTF8Length(FText);
  t := PrevWordBoundary(FCaret);
  Before := UTF8Copy(FText, 1, t);
  After  := UTF8Copy(FText, FCaret + 1, Len - FCaret);
  FText  := Before + After;
  FCaret := t;
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  ResetCaretBlink;
  Invalidate;
  DoChange;
end;

procedure TTyCustomEdit.DeleteWordForward;
var
  t, Len: Integer;
  Before, After: string;
  APPI: Integer;
begin
  if UserInputLocked then Exit;
  Len := UTF8Length(FText);
  if FCaret >= Len then Exit;
  BeginUndoStep(uskDelete);
  t := NextWordBoundary(FCaret);
  Before := UTF8Copy(FText, 1, FCaret);
  After  := UTF8Copy(FText, t + 1, Len - t);
  FText  := Before + After;
  // caret stays; collapse anchor
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  ResetCaretBlink;
  Invalidate;
  DoChange;
end;

function TTyCustomEdit.RealGetText: TCaption;
begin
  Result := FText;
end;

procedure TTyCustomEdit.RealSetText(const AValue: TCaption);
begin
  if FInActionChange then Exit;
  SetText(AValue);
end;

procedure TTyCustomEdit.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  FInActionChange := True;
  try
    inherited ActionChange(Sender, CheckDefaults);
  finally
    FInActionChange := False;
  end;
end;

procedure TTyCustomEdit.SetText(const AValue: TCaption);
begin
  { The published writer is by definition programmatic. CharCase applies to it as to typing
    (#122), as LCL's RealSetText does (customedit.inc:546). }
  SetTextInternal(ApplyCharCase(AValue), True);
end;

procedure TTyCustomEdit.SetTextInternal(const AValue: TCaption; AByCode: Boolean);
var
  APPI: Integer;
begin
  if FText = AValue then Exit;
  { #156: text the program sets -- or a form file loads -- is where undo starts, as a native
    edit's undo buffer starts at WM_SETTEXT: Ctrl+Z went back past it, emptied a pre-filled
    field and marked it Modified. A write that stands in for a keystroke is a step. }
  if AByCode then FUndoStack.Clear else BeginUndoStep(uskNone);
  FText := AValue;
  // Caret moves to end on SetText; collapse selection
  FCaret := UTF8Length(FText);
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  Invalidate;
  FTextChangeByCode := AByCode;
  try
    DoChange;
  finally
    FTextChangeByCode := False;
  end;
  if AByCode then FModified := False;
end;

procedure TTyCustomEdit.SetDisplayText(const AValue: TCaption);
var
  APPI: Integer;
begin
  if FText = AValue then Exit;
  BreakCoalescing;   // the next keystroke starts a step of its own
  FText := AValue;
  FCaret := UTF8Length(FText);
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  Invalidate;
end;

procedure TTyCustomEdit.SetCaretPos(AValue: Integer);
var
  Len: Integer;
begin
  Len := UTF8Length(FText);
  if AValue < 0 then AValue := 0;
  if AValue > Len then AValue := Len;
  if (FCaret = AValue) and (FSelAnchor = AValue) then Exit;
  BreakCoalescing;
  FCaret := AValue;
  FSelAnchor := AValue;  // direct CaretPos write collapses selection
  DefaultCaretAffinity;
  EnsureCaretVisible(Font.PixelsPerInch);
  ResetCaretBlink;
  Invalidate;
end;

procedure TTyCustomEdit.SetReadOnly(const AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue;
  Invalidate;
end;

procedure TTyCustomEdit.SetMaxLength(const AValue: Integer);
begin
  if FMaxLength = AValue then Exit;
  FMaxLength := AValue;
end;

procedure TTyCustomEdit.SetPasswordChar(const AValue: string);
var
  V: string;
begin
  if UTF8Length(AValue) > 1 then
    V := UTF8Copy(AValue, 1, 1)
  else
    V := AValue;
  { LCL's off-switch is #0, and `PasswordChar := #0` reaches this setter as a one-character
    string holding NUL. Treating it as a mask glyph is how a ported "stop masking" turned into
    "mask with an invisible character" -- text on screen, none of it readable, nothing raised. }
  if V = #0 then V := '';
  if FPasswordChar = V then Exit;
  FPasswordChar := V;
  { The pair is kept in sync in both directions, as LCL does (customedit.inc:374-387): '' is
    emNormal, ' ' is emNone (show nothing), anything else is emPassword. Assigning FEchoMode
    directly rather than through the property so the two setters cannot recurse. }
  if FPasswordChar = '' then
    FEchoMode := emNormal
  else if FPasswordChar = ' ' then
    FEchoMode := emNone
  else
    FEchoMode := emPassword;
  InvalidateWidthCache;
  Invalidate;
end;

procedure TTyCustomEdit.SetEchoMode(const AValue: TEchoMode);
begin
  if FEchoMode = AValue then Exit;
  FEchoMode := AValue;
  { The other direction of the same coupling (customedit.inc:408-424). emPassword keeps an
    already-chosen glyph and only supplies '*' when there is none. }
  case FEchoMode of
    emNormal: FPasswordChar := '';
    emNone:   FPasswordChar := ' ';
    emPassword:
      if (FPasswordChar = '') or (FPasswordChar = ' ') then FPasswordChar := '*';
  end;
  InvalidateWidthCache;
  Invalidate;
end;

procedure TTyCustomEdit.SetHideSelection(const AValue: Boolean);
begin
  if FHideSelection = AValue then Exit;
  FHideSelection := AValue;
  Invalidate;
end;

procedure TTyCustomEdit.SetTextHint(const AValue: TCaption);
begin
  if FTextHint = AValue then Exit;
  FTextHint := AValue;
  if FText = '' then Invalidate;
end;

procedure TTyCustomEdit.SetAlignment(const AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  // Alignment shifts the visual text/caret/selection start; the width cache
  // (relative offsets) is unaffected, only the draw start, so just repaint.
  Invalidate;
end;

procedure TTyCustomEdit.SetCharCase(const AValue: TEditCharCase);
begin
  if FCharCase = AValue then Exit;
  FCharCase := AValue;
  { #156: re-cased as LCL's SetCharCase re-cases it, through Text := -- OnChange fires, and the
    undo history starts again from the re-cased text, as after any write by code. }
  if (FText <> '') and (FCharCase <> ecNormal) then
    SetTextInternal(ApplyCharCase(FText), True);
end;

function TTyCustomEdit.ApplyCharCase(const AStr: string): string;
begin
  case FCharCase of
    ecUppercase: Result := UTF8UpperCase(AStr);
    ecLowerCase: Result := UTF8LowerCase(AStr);
  else
    Result := AStr;
  end;
end;

// ---- Width cache helpers ----

procedure TTyCustomEdit.InvalidateWidthCache;
begin
  FWidthCacheValid := False;
  { The gate's answer and the run table both hang off the TEXT, and this is the one call
    every text mutation already makes -- so it is where they are dropped too, rather than in
    fourteen places that would eventually stop agreeing. }
  FBidiGateValid := False;
  FBidiValid := False;
  FBidiActive := False;
  { And the caret's affinity with it, for the same reason and by the same argument: after a
    text mutation the caret is an insertion point, which by definition stands after what was
    just written. Only the mouse and the arrow keys ever leave it otherwise, and both of
    those set it themselves. }
  FCaretAfterPrev := True;
end;

function TTyCustomEdit.EffectiveFontSize(const S: TTyStyleSet): Integer;
begin
  // Route through the shared resolver so a skin that suppresses TyEdit's font-size gets the
  // theme's --font-size-base (matching default), not a hardcoded 12pt that reads as enlarged.
  Result := ResolveFontSize(S);
end;

// ---- Text measurement helpers ----

function TTyCustomEdit.TextStartX(APPI: Integer): Integer;
begin
  // Same inset logic as RenderTo: left padding scaled at APPI, then the leading widget (#334);
  // the widget alone when its zone is the inset (#369, LeftReserveIsInset)
  Result := LeftReserve(APPI);
  if (Result <= 0) or not LeftReserveIsInset then
    Result := Result + MulDiv(CurrentStyle.Padding.Left, APPI, 96);
end;

function TTyCustomEdit.AlignOffset(APPI: Integer): Integer;
var
  Widths: TTyIntArray;
  StartX, RightPad, ViewWidth, TotalTextWidth, Slack: Integer;
begin
  Result := 0;
  if FAlignment = taLeftJustify then Exit;
  if ClientWidth <= 0 then Exit;
  StartX := TextStartX(APPI);
  RightPad := TextRightInset(APPI);
  ViewWidth := ClientWidth - StartX - RightPad;
  if ViewWidth <= 0 then Exit;
  Widths := MeasureCodepointWidths(APPI);
  TotalTextWidth := Widths[Length(Widths) - 1];
  // Overflowing text is left-pinned and scroll-driven; alignment is moot.
  Slack := ViewWidth - TotalTextWidth;
  if Slack <= 0 then Exit;
  case FAlignment of
    taRightJustify: Result := Slack;
    taCenter:       Result := Slack div 2;
  end;
end;

function TTyCustomEdit.RightReserve(APPI: Integer): Integer;
begin
  Result := 0;   // plain edit reserves nothing on the right (byte-identical)
end;

function TTyCustomEdit.RightReserveIsInset: Boolean;
begin
  Result := False;
end;

function TTyCustomEdit.TextRightInset(APPI: Integer): Integer;
begin
  Result := RightReserve(APPI);
  if (Result <= 0) or not RightReserveIsInset then
    Result := Result + MulDiv(CurrentStyle.Padding.Right, APPI, 96);
end;

procedure TTyCustomEdit.PaintTrailing(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet);
begin
  // default: no trailing widget
end;

function TTyCustomEdit.TrailingZone(APPI: Integer): TRect;
var
  S: TTyStyleSet;
begin
  S := CurrentStyle;
  Result := TyTrailingZone(Rect(0, 0, ClientWidth, ClientHeight), RightReserve(APPI),
    MulDiv(S.Padding.Top, APPI, 96), MulDiv(S.Padding.Bottom, APPI, 96));
end;

function TTyCustomEdit.TrailingShowsArrow: Boolean;
begin
  Result := True;
end;

function TTyCustomEdit.LeftReserve(APPI: Integer): Integer;
begin
  Result := 0;   // plain edit reserves nothing on the left (byte-identical)
end;

function TTyCustomEdit.LeftReserveIsInset: Boolean;
begin
  Result := False;
end;

procedure TTyCustomEdit.PaintLeading(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet);
begin
  // default: no leading widget
end;

function TTyCustomEdit.LeadingZone(APPI: Integer): TRect;
var
  S: TTyStyleSet;
begin
  S := CurrentStyle;
  Result := TyLeadingZone(Rect(0, 0, ClientWidth, ClientHeight), LeftReserve(APPI),
    MulDiv(S.Padding.Top, APPI, 96), MulDiv(S.Padding.Bottom, APPI, 96));
end;

function TTyCustomEdit.PointInWidget(X, Y: Integer): Boolean;
var
  ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  Result := ((RightReserve(ppi) > 0) and PtInRect(TrailingZone(ppi), Point(X, Y)))
         or ((LeftReserve(ppi) > 0) and PtInRect(LeadingZone(ppi), Point(X, Y)));
end;

function TTyCustomEdit.ZoneCursor: TCursor;
begin
  Result := crArrow;
end;

procedure TTyCustomEdit.ReservesChanged;
var
  ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  ClampScrollX(ppi);
  if FFocusVisit then EnsureCaretVisible(ppi);
  Invalidate;
end;

function TTyCustomEdit.UserInputLocked: Boolean;
begin
  Result := FReadOnly;
end;

{ Swap in the arrow over the trailing widget and put the control's own cursor back on the way
  out -- the way TTySpinButtons does over the spin buttons. }
procedure TTyCustomEdit.SetTrailingArrow(AOn: Boolean);
begin
  if AOn = FTrailingArrow then
  begin
    { Still over the widget, whose cursor may have changed since (#334: ButtonCursor). }
    if AOn and (Cursor <> ZoneCursor) then Cursor := ZoneCursor;
    Exit;
  end;
  if AOn then
  begin
    FCursorBeforeTrailing := Cursor;
    Cursor := ZoneCursor;
  end
  else
    Cursor := FCursorBeforeTrailing;
  FTrailingArrow := AOn;
end;

function TTyCustomEdit.DisplayText: string;
var
  i, n: Integer;
begin
  if FPasswordChar = '' then
  begin
    Result := FText;
    Exit;
  end;
  n := UTF8Length(FText);
  Result := '';
  for i := 1 to n do
    Result := Result + FPasswordChar;
end;

function TTyCustomEdit.MeasureCodepointWidths(APPI: Integer): TTyIntArray;
// Returns an array of Length=UTF8Length(FText)+1 cumulative x positions (in px)
// relative to the text start, measured on a shared lazy bitmap.
// The result is cached; rebuilds when font/ppi/text/passwordchar change.
// When PasswordChar is active, measurement is done on the masked string so that
// caret positions stay 1:1 with the displayed glyphs.
var
  S: TTyStyleSet;
  EffSize: Integer;
  i, Len: Integer;
  Disp: string;
begin
  S := CurrentStyle;
  EffSize := EffectiveFontSize(S);
  Len := UTF8Length(FText);

  // Check if cache is still valid (includes password char so toggling invalidates)
  if FWidthCacheValid
    and (FWidthCacheFontName = S.FontName)
    and (FWidthCacheFontSize = EffSize)
    and (FWidthCachePPI = APPI)
    and (FWidthCachePassword = FPasswordChar)
    and (Length(FWidthCache) = Len + 1)
  then
  begin
    Result := FWidthCache;
    Exit;
  end;

  // (Re)build cache — measure using the display (masked) string
  Disp := DisplayText;

  SetLength(FWidthCache, Len + 1);
  FWidthCache[0] := 0;

  if Len > 0 then
  begin
    // Ensure measuring bitmap exists (lazy creation)
    if FMeasureBmp = nil then
      FMeasureBmp := TBGRABitmap.Create(1, 1);

    // Configure the font identically to TTyPainter.DrawText so measured glyph
    // widths match what is actually drawn (same BGRA engine + height semantics).
    TyConfigureTextFont(FMeasureBmp, S.FontName, EffSize, S.FontWeight, APPI);

    // Cumulative widths via PREFIX measurement on the display string:
    // matches the whole-string draw, capturing kerning/hinting between glyphs.
    for i := 1 to Len do
      FWidthCache[i] := FMeasureBmp.TextSize(UTF8Copy(Disp, 1, i)).cx;
  end;

  FWidthCacheFontName := S.FontName;
  FWidthCacheFontSize := EffSize;
  FWidthCachePPI := APPI;
  FWidthCachePassword := FPasswordChar;
  FWidthCacheValid := True;
  Result := FWidthCache;
end;

// ---- Bidirectional layout ----------------------------------------------------------
//
// WHY THIS EXISTS. MeasureCodepointWidths answers "where is codepoint N" with a cumulative
// sum taken in STRING order. That is exactly right for Latin and CJK and simply untrue once
// the glyphs have been reordered: c2cfafc taught TTyPainter to draw a mixed Arabic/Latin
// line in visual order, and until this the edit still walked its prefix sum -- so an Arabic
// field DREW right and SELECTED wrong. Clicking a glyph put the caret on a different one,
// arrow keys jumped across runs, and a drag-selection highlighted glyphs the user had not
// dragged over.
//
// WHY NOT TTyPainter.TextCaretX / TextCharIndexAtX, which exist for exactly this. Two
// reasons, both structural:
//
//   * they lay out on the painter's FBmp, which only exists between BeginPaint and EndPaint.
//     A caret is asked for from mouse handlers, key handlers, the scroller and the blink
//     timer, and none of those are painting. Standing a whole painter up per query would be
//     a TBidiTextLayout per keystroke -- the shape of the bug that once cost TTyMemo half a
//     second of latency per key.
//   * TextCaretX answers with TBidiTextLayout.GetCaret, which resolves a direction boundary
//     towards the run that ENDS there and discards the other position. In "ab<alef><bet>cd"
//     that makes codepoints 2 and 4 the same pixel with no way to tell them apart, and the
//     far end of the embedded run unreachable by any index at all.
//
// So the line is laid out here instead, ONCE per text/font/PPI change, and every query is an
// array lookup afterwards. The duplication is deliberate and pinned:
// test.edit.bidi.EditCaretAgreesWithThePainterForUnambiguousIndices renders the same string
// through TTyPainter.TextCaretX and requires the same pixel for every index the painter can
// express, so the two cannot drift apart in silence.

procedure TTyCustomEdit.EnsureBidiLayout(APPI: Integer);
var
  S: TTyStyleSet;
  EffSize, i, r, n, a, b, x: Integer;
  Disp: string;
  lay: TBidiTextLayout;
begin
  { THE GATE. Whether a line needs reordering depends on the TEXT and nothing else, so the
    answer outlives a font or PPI change and is kept rather than rescanned. TyTextHasRTL
    rejects ASCII in one compare and CJK, Cyrillic and Greek on the lead byte without
    decoding, and it runs once per text change -- so a left-to-right field's per-query cost
    is the Boolean test below and nothing more.

    It is asked about the DISPLAY text, not about FText: a password field draws a column of
    identical ASCII mask characters, and laying THOSE out bidirectionally would walk the
    caret backwards through a mask that has no direction. }
  if not FBidiGateValid then
  begin
    FBidiGateValid := True;
    FBidiHasRTL := TyTextHasRTL(DisplayText);
    if not FBidiHasRTL then
    begin
      FBidiValid := False;
      FBidiActive := False;
    end;
  end;
  if not FBidiHasRTL then Exit;

  S := CurrentStyle;
  EffSize := EffectiveFontSize(S);
  n := UTF8Length(FText);
  if FBidiValid
    and (FBidiKeyFont = S.FontName)
    and (FBidiKeySize = EffSize)
    and (FBidiKeyPPI = APPI)
    and (FBidiKeyPassword = FPasswordChar)
    and (Length(FBidiLead) = n + 1)
  then
    Exit;

  FBidiValid := True;
  FBidiActive := False;
  FBidiKeyFont := S.FontName;
  FBidiKeySize := EffSize;
  FBidiKeyPPI := APPI;
  FBidiKeyPassword := FPasswordChar;
  SetLength(FBidiRuns, 0);
  SetLength(FBidiOrder, 0);
  SetLength(FBidiLead, 0);
  SetLength(FBidiTrail, 0);
  if n = 0 then Exit;

  Disp := DisplayText;
  if FMeasureBmp = nil then
    FMeasureBmp := TBGRABitmap.Create(1, 1);
  // The same four lines MeasureCodepointWidths runs, and for the same reason: the layout
  // borrows this bitmap's FontRenderer, so its metrics are the ones DrawText will use.
  TyConfigureTextFont(FMeasureBmp, S.FontName, EffSize, S.FontWeight, APPI);

  lay := TBidiTextLayout.Create(FMeasureBmp.FontRenderer, Disp);
  try
    { TopLeft at the origin makes every x below relative to the TEXT START -- the same
      origin FWidthCache uses -- so the callers' existing "content left + align offset +
      width - scroll" arithmetic is untouched. AvailableWidth is left unset for the same
      reason TTyPainter.BuildLineLayout leaves it unset: this is a single-line control, and
      an unset width also stops the layout right-aligning a right-to-left paragraph on its
      own, which would be the MIRRORING half of the job and that half is not built. }
    lay.TopLeft := PointF(0, 0);
    SetLength(FBidiLead, n + 1);
    SetLength(FBidiTrail, n + 1);
    { Seed both arrays from the plain caret query so that an index no run claims (BGRA owes
      us a partition of 0..n, but a zero here would be a caret at the left margin rather
      than a visible wrong answer) still gets a defensible number. The run walk below then
      overwrites every index it owns. }
    for i := 0 to n do
    begin
      x := Round(lay.GetCaret(i).Top.x);
      FBidiLead[i] := x;
      FBidiTrail[i] := x;
    end;
    SetLength(FBidiRuns, lay.PartCount);
    for r := 0 to lay.PartCount - 1 do
    begin
      a := lay.PartStartIndex[r];
      b := lay.PartEndIndex[r];
      FBidiRuns[r].First := a;
      FBidiRuns[r].Last := b;
      FBidiRuns[r].RTL := lay.PartRightToLeft[r];
      FBidiRuns[r].Left := Round(lay.PartRectF[r].Left);
      FBidiRuns[r].Right := Round(lay.PartRectF[r].Right);
      for i := a to b do
      begin
        { The run's OWN end carets at its edges. Asking GetCaret there is what collapses the
          two sides of a boundary onto one; asking the run resolves it, because a run has
          exactly one start and one end and they are never the same point. Strictly inside
          a run there is no ambiguity and GetCaret is exact. }
        if i = a then x := Round(lay.PartStartCaret[r].Top.x)
        else if i = b then x := Round(lay.PartEndCaret[r].Top.x)
        else x := Round(lay.GetCaret(i).Top.x);
        if i < b then FBidiLead[i] := x;    // boundary i faces the character i, which is in this run
        if i > a then FBidiTrail[i] := x;   // ...and character i-1, likewise
      end;
    end;
  finally
    lay.Free;
  end;

  { Run indices in left-to-right SCREEN order, for the arrow keys: "the next glyph to the
    right" is in the next run along, which is not the next run in logical order. Insertion
    sort because a line has a handful of runs, not thousands. }
  SetLength(FBidiOrder, Length(FBidiRuns));
  for r := 0 to High(FBidiRuns) do
  begin
    i := r;
    while (i > 0) and (FBidiRuns[FBidiOrder[i - 1]].Left > FBidiRuns[r].Left) do
    begin
      FBidiOrder[i] := FBidiOrder[i - 1];
      Dec(i);
    end;
    FBidiOrder[i] := r;
  end;
  FBidiActive := Length(FBidiRuns) > 0;
end;

function TTyCustomEdit.BidiRunEdgeX(ARun, AIndex: Integer): Integer;
begin
  { At the run's logical END only Trail was written from this run; everywhere else Lead was.
    (Both arrays hold the same number except at a direction boundary.) }
  if AIndex >= FBidiRuns[ARun].Last then
    Result := FBidiTrail[FBidiRuns[ARun].Last]
  else
    Result := FBidiLead[AIndex];
end;

function TTyCustomEdit.BidiCaretRun: Integer;
var
  r: Integer;
begin
  { The affinity names which neighbouring character the caret is standing against, and that
    character's run is the one it belongs to. At the two ends of the line only one of the
    two rules can be satisfied, so the other is the fallback. }
  for r := 0 to High(FBidiRuns) do
    if FCaretAfterPrev then
    begin
      if (FCaret > FBidiRuns[r].First) and (FCaret <= FBidiRuns[r].Last) then Exit(r);
    end
    else
      if (FCaret >= FBidiRuns[r].First) and (FCaret < FBidiRuns[r].Last) then Exit(r);
  for r := 0 to High(FBidiRuns) do
    if (FCaret >= FBidiRuns[r].First) and (FCaret <= FBidiRuns[r].Last) then Exit(r);
  Result := -1;
end;

function TTyCustomEdit.BidiNeighbourRun(ARun, ADir: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FBidiOrder) do
    if FBidiOrder[i] = ARun then
    begin
      if ADir > 0 then
      begin
        if i < High(FBidiOrder) then Result := FBidiOrder[i + 1];
      end
      else
        if i > 0 then Result := FBidiOrder[i - 1];
      Exit;
    end;
end;

function TTyCustomEdit.UsesBidiCaret(APPI: Integer): Boolean;
begin
  EnsureBidiLayout(APPI);
  Result := FBidiActive;
end;

procedure TTyCustomEdit.DefaultCaretAffinity;
begin
  FCaretAfterPrev := True;
end;

function TTyCustomEdit.MoveCaretVisual(ADir, APPI: Integer): Boolean;
var
  Len, r, q, j: Integer;
begin
  Len := UTF8Length(FText);
  EnsureBidiLayout(APPI);
  if not FBidiActive then
  begin
    // No reordering: one glyph right IS one codepoint forward. Byte-identical to the
    // Inc/Dec this replaced.
    j := FCaret + ADir;
    Result := (j >= 0) and (j <= Len);
    if Result then
    begin
      FCaret := j;
      FCaretAfterPrev := True;
    end;
    Exit;
  end;

  r := BidiCaretRun;
  if r < 0 then Exit(False);
  { Inside a right-to-left run the screen and the string run opposite ways, so a rightward
    keypress is a BACKWARD step through the codepoints. This one line is the whole of
    "Left and Right are visual movement in text". }
  if FBidiRuns[r].RTL then j := FCaret - ADir else j := FCaret + ADir;
  if (j >= FBidiRuns[r].First) and (j <= FBidiRuns[r].Last) then
  begin
    FCaret := j;
    FCaretAfterPrev := j > FBidiRuns[r].First;
    Exit(True);
  end;

  { The step left the run: cross to the one that sits next to it ON SCREEN and land one
    glyph inside it, measured from the edge we arrived at. Landing ON that edge instead
    would be a keypress that did not move the caret, because a run's near edge is the same
    point as its neighbour's far edge. }
  q := BidiNeighbourRun(r, ADir);
  if q < 0 then Exit(False);
  if ADir > 0 then
  begin
    if FBidiRuns[q].RTL then j := FBidiRuns[q].Last - 1 else j := FBidiRuns[q].First + 1;
  end
  else
    if FBidiRuns[q].RTL then j := FBidiRuns[q].First + 1 else j := FBidiRuns[q].Last - 1;
  FCaret := j;
  FCaretAfterPrev := j > FBidiRuns[q].First;
  Result := True;
end;

// ---- Scroll helpers ----

procedure TTyCustomEdit.ClampScrollX(APPI: Integer);
var
  Widths: TTyIntArray;
  TotalTextWidth, ViewWidth, MaxScroll: Integer;
  RightPad, StartX: Integer;
begin
  if ClientWidth <= 0 then Exit;
  StartX := TextStartX(APPI);
  RightPad := TextRightInset(APPI);
  ViewWidth := (ClientWidth - StartX - RightPad);
  if ViewWidth < 0 then ViewWidth := 0;
  Widths := MeasureCodepointWidths(APPI);
  TotalTextWidth := Widths[Length(Widths) - 1];
  MaxScroll := TotalTextWidth - ViewWidth;
  if MaxScroll < 0 then MaxScroll := 0;
  if FScrollX > MaxScroll then FScrollX := MaxScroll;
  if FScrollX < 0 then FScrollX := 0;
end;

procedure TTyCustomEdit.EnsureCaretVisible(APPI: Integer);
var
  Widths: TTyIntArray;
  StartX, RightPad, ViewRight, ViewWidth, MaxScroll: Integer;
  Margin, TotalTextWidth: Integer;
  CaretPx: Integer;
begin
  if ClientWidth <= 0 then Exit;
  StartX := TextStartX(APPI);
  RightPad := TextRightInset(APPI);
  ViewRight := ClientWidth - RightPad;
  ViewWidth := ViewRight - StartX;
  if ViewWidth < 0 then ViewWidth := 0;

  Widths := MeasureCodepointWidths(APPI);
  TotalTextWidth := Widths[Length(Widths) - 1];

  // Margin: 2 scaled device px
  Margin := MulDiv(2, APPI, 96);

  // Clamp to valid max first
  MaxScroll := TotalTextWidth - ViewWidth;
  if MaxScroll < 0 then MaxScroll := 0;

  { Caret position in control coordinates (before scroll adjustment). Asked of the DRAWN
    caret rather than of the prefix sum: those are the same number for left-to-right text
    and only the drawn one is right for the rest -- and scrolling to where the caret is not
    would leave the user typing off-screen. }
  CaretPx := CaretDrawX(APPI);

  // Scroll right if caret beyond right edge
  if CaretPx - FScrollX > ViewRight - Margin then
    FScrollX := CaretPx - (ViewRight - Margin);

  // Scroll left if caret before left edge
  if CaretPx - FScrollX < StartX + Margin then
    FScrollX := CaretPx - (StartX + Margin);

  // Clamp
  if FScrollX > MaxScroll then FScrollX := MaxScroll;
  if FScrollX < 0 then FScrollX := 0;
  UpdateImeCaret;
end;

procedure TTyCustomEdit.UpdateImeCaret;
{ Keep the Windows IME composition window pinned to the on-screen caret so CJK
  candidates appear at the caret, not the screen origin (we draw our own caret, so
  there is no system caret for the IME to track). Geometry mirrors RenderTo. }
var
  ppi: Integer;
  S: TTyStyleSet;
begin
  if not Focused then Exit;
  ppi := Font.PixelsPerInch;
  S := CurrentStyle;
  TySetImeCaretPos(Self,
    CaretDrawX(ppi) + AlignOffset(ppi) - FScrollX,
    MulDiv(S.Padding.Top, ppi, 96));
end;

// ---- Word-boundary helpers ----
// Pure codepoint logic over FText (no widget/paint dependency) so they are
// unit-testable like TyScrollThumbRect. Indices are codepoint counts in
// 0..UTF8Length(FText). cp@k denotes UTF8Copy(FText, k+1, 1).

function TTyCustomEdit.IsWordCodepoint(const CP: string): Boolean;
// A word codepoint is anything that is not whitespace and not ASCII punctuation.
// Whitespace: #32 (space), #9 (tab), U+00A0 (no-break space).
// ASCII punctuation: ! " # $ % & ' ( ) * + , - . / : ; < = > ? @ [ \ ] ^ ` { | } ~
// All other codepoints (letters, digits, CJK, emoji, combining marks) are words.
const
  ASCII_PUNCT = '!"#$%&''()*+,-./:;<=>?@[\]^`{|}~';
  NBSP = #$C2#$A0;  // U+00A0 in UTF-8
begin
  if CP = '' then
    Exit(False);
  // Whitespace
  if (CP = #32) or (CP = #9) or (CP = NBSP) then
    Exit(False);
  // ASCII punctuation (single-byte codepoints only)
  if (Length(CP) = 1) and (Pos(CP[1], ASCII_PUNCT) > 0) then
    Exit(False);
  Result := True;
end;

function TTyCustomEdit.NextWordBoundary(AIdx: Integer): Integer;
var
  i, Len: Integer;
begin
  Len := UTF8Length(FText);
  if AIdx < 0 then AIdx := 0;
  if AIdx > Len then AIdx := Len;
  i := AIdx;
  // Skip the current word run, then skip the following non-word run.
  while (i < Len) and IsWordCodepoint(UTF8Copy(FText, i + 1, 1)) do
    Inc(i);
  while (i < Len) and not IsWordCodepoint(UTF8Copy(FText, i + 1, 1)) do
    Inc(i);
  Result := i;
end;

function TTyCustomEdit.PrevWordBoundary(AIdx: Integer): Integer;
var
  i, Len: Integer;
begin
  Len := UTF8Length(FText);
  if AIdx < 0 then AIdx := 0;
  if AIdx > Len then AIdx := Len;
  i := AIdx;
  // Skip the preceding non-word run, then skip the preceding word run.
  while (i > 0) and not IsWordCodepoint(UTF8Copy(FText, i, 1)) do
    Dec(i);
  while (i > 0) and IsWordCodepoint(UTF8Copy(FText, i, 1)) do
    Dec(i);
  Result := i;
end;

// ---- Mouse caret hit-test ----

function TTyCustomEdit.CaretIndexAtX(AX: Integer): Integer;
var
  Ignored: Boolean;
begin
  Result := CaretIndexAtX(AX, Ignored);
end;

function TTyCustomEdit.CaretIndexAtX(AX: Integer; out AAfterPrev: Boolean): Integer;
var
  APPI: Integer;
  Widths: TTyIntArray;
  StartX: Integer;
  RelX: Integer;
  Len, i, r, best, bestErr, err, ex: Integer;
  MidPoint: Integer;
begin
  APPI := Font.PixelsPerInch;
  StartX := TextStartX(APPI);
  // Account for horizontal scroll (add FScrollX) and alignment shift (subtract
  // AlignOffset) so clicks map to the right codepoint under center/right align.
  RelX := AX - StartX - AlignOffset(APPI) + FScrollX;
  Len := UTF8Length(FText);
  AAfterPrev := True;

  EnsureBidiLayout(APPI);
  if FBidiActive then
  begin
    { Which RUN the click landed in decides half the answer: at a direction boundary the
      codepoint index alone is two different places on screen, so a hit test that returned
      only the index would leave the caret to guess -- and a click on the far side of an
      embedded run would draw the caret on the near side. }
    r := FBidiOrder[0];
    for i := 0 to High(FBidiOrder) do
    begin
      r := FBidiOrder[i];
      if RelX < FBidiRuns[r].Right then Break;
    end;
    { Nearest boundary WITHIN that run. Scanned rather than bisected: a run's boundaries
      descend for right-to-left text, and a handful of comparisons is nothing next to the
      layout this is reading. }
    best := FBidiRuns[r].First;
    bestErr := MaxInt;
    for i := FBidiRuns[r].First to FBidiRuns[r].Last do
    begin
      ex := BidiRunEdgeX(r, i);
      err := Abs(ex - RelX);
      if err < bestErr then
      begin
        bestErr := err;
        best := i;
      end;
    end;
    { The caret belongs to the run the user aimed at: against the character after it at the
      run's logical start, against the one before it everywhere else. }
    AAfterPrev := best > FBidiRuns[r].First;
    Exit(best);
  end;

  if RelX <= 0 then
  begin
    Result := 0;
    Exit;
  end;

  Widths := MeasureCodepointWidths(APPI);

  if RelX >= Widths[Len] then
  begin
    Result := Len;
    Exit;
  end;

  // Walk codepoints: find the boundary nearest to RelX
  // Boundaries are at Widths[0]=0, Widths[1], ..., Widths[Len]
  // Boundary i is at Widths[i]; for each inter-boundary gap pick the nearest
  Result := 0;
  for i := 0 to Len - 1 do
  begin
    MidPoint := (Widths[i] + Widths[i + 1]) div 2;
    if RelX <= MidPoint then
    begin
      Result := i;
      Exit;
    end;
    Result := i + 1;
  end;
end;

// ---- Caret pixel position helper ----

function TTyCustomEdit.CaretPixelXAt(ACaretIndex, APPI: Integer): Integer;
var
  Widths: TTyIntArray;
  Len: Integer;
begin
  Len := UTF8Length(FText);
  if ACaretIndex < 0 then ACaretIndex := 0;
  if ACaretIndex > Len then ACaretIndex := Len;
  Result := TextStartX(APPI);
  if Len = 0 then
    Exit;
  Widths := MeasureCodepointWidths(APPI);
  Result := Result + Widths[ACaretIndex];
end;

function TTyCustomEdit.CaretDrawXAt(ACaretIndex, APPI: Integer; AAfterPrev: Boolean): Integer;
var
  Len: Integer;
begin
  { The gate first and the clamp afterwards, deliberately: CaretPixelXAt clamps for itself,
    so a left-to-right field must not pay a second UTF8Length walk of its own text on the
    way past. Measured: with the clamp in front, this cost ~380ns more per query than the
    call it delegates to; behind it, the difference is the Boolean test below. }
  EnsureBidiLayout(APPI);
  if not FBidiActive then
    Exit(CaretPixelXAt(ACaretIndex, APPI));   // the prefix sum, untouched
  Len := UTF8Length(FText);
  if ACaretIndex < 0 then ACaretIndex := 0;
  if ACaretIndex > Len then ACaretIndex := Len;
  if AAfterPrev then
    Result := TextStartX(APPI) + FBidiTrail[ACaretIndex]
  else
    Result := TextStartX(APPI) + FBidiLead[ACaretIndex];
end;

function TTyCustomEdit.CaretDrawX(APPI: Integer): Integer;
begin
  Result := CaretDrawXAt(FCaret, APPI, FCaretAfterPrev);
end;

// ---- Clipboard implementation ----

function TTyCustomEdit.ReadClipboardText: string;
begin
  Result := Clipboard.AsText;
end;

procedure TTyCustomEdit.WriteClipboardText(const S: string);
begin
  Clipboard.AsText := S;
end;

procedure TTyCustomEdit.CopyToClipboard;
begin
  if FPasswordChar <> '' then Exit;
  if not HasSelection then Exit;
  WriteClipboardText(SelText);
end;

procedure TTyCustomEdit.CutToClipboard;
begin
  if FPasswordChar <> '' then Exit;
  if UserInputLocked then begin CopyToClipboard; Exit; end;
  if not HasSelection then Exit;
  BeginUndoStep(uskCut);
  WriteClipboardText(SelText);
  FSuspendUndo := True;
  try
    DeleteSelection;
  finally
    FSuspendUndo := False;
  end;
  DoChange;  // composite op fires OnChange once (inner DeleteSelection was suppressed)
end;

procedure TTyCustomEdit.PasteFromClipboard;
var
  S: string;
  i: Integer;
  Filtered: string;
  TextBefore: string;
begin
  if UserInputLocked then Exit;
  S := ReadClipboardText;
  if S = '' then Exit;  // truly empty clipboard: full no-op
  { #156: nothing to delete and nothing that would go in -- a NumbersOnly field handed letters,
    say -- is no edit: it took an undo step, and that dropped the redo list. }
  if not HasSelection
     and (FilterInsert(StringReplace(StringReplace(S, #13, '', [rfReplaceAll]), #10, '',
       [rfReplaceAll])) = '') then Exit;
  TextBefore := FText;
  // Capture ONE undo step up front; suppress the inner DeleteSelection /
  // InjectStringAt steps so the whole paste reverts in a single undo.
  BeginUndoStep(uskPaste);
  FSuspendUndo := True;
  try
    // Strip CR and LF characters (single-line control)
    Filtered := '';
    for i := 1 to Length(S) do
      if (S[i] <> #13) and (S[i] <> #10) then
        Filtered := Filtered + S[i];
    // Even if Filtered='', the clipboard was non-empty so selection must be deleted.
    // (Don't Exit here: flow must reach the post-block DoChange so the deleted
    // selection still notifies once.)
    if HasSelection then
      DeleteSelection;
    if Filtered <> '' then
      InjectStringAt(Filtered);  // insert at caret
  finally
    FSuspendUndo := False;
  end;
  // Composite op fires OnChange exactly once, only if the text actually changed
  // (inner DeleteSelection/InjectStringAt were suppressed via FSuspendUndo).
  if FText <> TextBefore then
    DoChange;
end;

function TTyCustomEdit.FilterInsert(const AText: string): string;
var
  i: Integer;
begin
  Result := AText;   // no filtering by default => plain edits are byte-identical
  { #156: NumbersOnly holds for a paste and a SelText write as for a typed key -- digits only. }
  if FNumbersOnly then
  begin
    Result := '';
    for i := 1 to Length(AText) do
      if AText[i] in ['0'..'9'] then Result := Result + AText[i];
  end;
end;

procedure TTyCustomEdit.InjectStringAt(const AStr: string);
var Before, After, Ins: string; InsLen, room, APPI: Integer;
begin
  if AStr = '' then Exit;
  if UserInputLocked and not FSelTextByCode then Exit;
  // Subclass filter (numeric-only etc.); selection is already deleted by the caller (paste/IME),
  // so FText/FCaret here are the residual text + insert point the filter judges against.
  Ins := FilterInsert(AStr);
  if Ins = '' then Exit;
  // CharCase also applies to bulk insertion (paste / SelText write).
  Ins := ApplyCharCase(Ins);
  if FMaxLength > 0 then
  begin
    room := FMaxLength - UTF8Length(FText);
    if room <= 0 then Exit;
    if UTF8Length(Ins) > room then Ins := UTF8Copy(Ins, 1, room);
  end;
  BeginUndoStep(uskPaste);
  Before := UTF8Copy(FText, 1, FCaret);
  After  := UTF8Copy(FText, FCaret + 1, UTF8Length(FText) - FCaret);
  FText  := Before + Ins + After;
  InsLen := UTF8Length(Ins);
  FCaret := FCaret + InsLen;
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  EnsureCaretVisible(APPI);
  ResetCaretBlink;
  Invalidate;
  DoChange;
end;

// ---- Mouse overrides ----

procedure TTyCustomEdit.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Clicks: Integer;
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    if ssShift in Shift then
    begin
      // Shift+click EXTENDS the selection: move the caret to the click but keep the
      // existing anchor (do NOT collapse). A following drag keeps extending from it.
      BreakCoalescing;
      FCaret := CaretIndexAtX(X, FCaretAfterPrev);
      FMouseSelecting := True;
      EnsureCaretVisible(Font.PixelsPerInch);
      Invalidate;
    end
    else
    begin
      { The click sequence, counted here because LCL has no native triple-click and only
        marks the 2nd press with ssDouble. 2 = word, 3 = line (the whole single-line text);
        1 (and a wrapped 4+) is a plain caret placement. }
      Clicks := TyMultiClickCount(ssDouble in Shift, X, Y, FLastClickX, FLastClickY,
        FLastClickTick, FClickCount, Font.PixelsPerInch);
      if Clicks = 2 then
      begin
        // Double-click: select the word under the pointer (was: select all). A password has
        // no words to show -- the whole of it, as a native password field does (#156).
        if FPasswordChar <> '' then SelectAll else SelectWordAt(CaretIndexAtX(X));
        FMouseSelecting := False;
      end
      else if Clicks = 3 then
      begin
        // Triple-click: select the "line" -- the whole text for a single-line edit.
        SelectAll;
        FMouseSelecting := False;
      end
      else
      begin
        if Clicks > 3 then FClickCount := 1;   // wrap the sequence back to a plain click
        // Single click: position caret, collapse selection, begin a drag-select.
        BreakCoalescing;
        // The hit test reports which RUN was aimed at, and at a direction boundary that is
        // the difference between the caret appearing under the pointer and appearing at the
        // far end of an embedded run.
        FCaret := CaretIndexAtX(X, FCaretAfterPrev);
        FSelAnchor := FCaret;
        FMouseSelecting := True;
        EnsureCaretVisible(Font.PixelsPerInch);
        Invalidate;
      end;
    end;
    try
      if CanFocus then
        SetFocus;
    except
      // Ignore focus errors in headless/test environments
    end;
  end;
end;

procedure TTyCustomEdit.SelectWordAt(AIdx: Integer);
var
  Len, p, ws, we: Integer;
  refWord: Boolean;
begin
  BreakCoalescing;
  Len := UTF8Length(FText);
  if Len = 0 then
  begin
    FCaret := 0;
    FSelAnchor := 0;
    DefaultCaretAffinity;
    Invalidate;
    Exit;
  end;
  if AIdx < 0 then AIdx := 0;
  if AIdx > Len then AIdx := Len;
  // Classify the codepoint the click sits on: the one to the RIGHT of boundary AIdx,
  // or (at end of text) the one to its left. Then expand over the maximal run of the
  // SAME class -- a word run for a word codepoint, a punctuation/space run otherwise.
  if AIdx >= Len then p := Len - 1 else p := AIdx;
  refWord := IsWordCodepoint(UTF8Copy(FText, p + 1, 1));
  ws := p;
  while (ws > 0) and (IsWordCodepoint(UTF8Copy(FText, ws, 1)) = refWord) do Dec(ws);
  we := p + 1;
  while (we < Len) and (IsWordCodepoint(UTF8Copy(FText, we + 1, 1)) = refWord) do Inc(we);
  FSelAnchor := ws;
  FCaret := we;
  DefaultCaretAffinity;
  EnsureCaretVisible(Font.PixelsPerInch);
  ResetCaretBlink;
  Invalidate;
end;

procedure TTyCustomEdit.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
begin
  inherited DoContextPopup(MousePos, Handled);   // fires OnContextPopup (it may set Handled)
  if Handled then Exit;
  // A user-assigned PopupMenu wins: leave Handled False so LCL's WMContextMenu shows it.
  if PopupMenu <> nil then Exit;
  // No user menu: show the default themed one at the click point and consume the event.
  if FTextMenu = nil then FTextMenu := TTyTextEditMenu.Create(Self);
  FTextMenu.Popup(MousePos);
  Handled := True;
end;

procedure TTyCustomEdit.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  if not IsEnabled then Exit;
  inherited MouseMove(Shift, X, Y);
  if FMouseSelecting then
  begin
    // Drag-select: move caret, keep anchor fixed
    BreakCoalescing;
    FCaret := CaretIndexAtX(X, FCaretAfterPrev);
    EnsureCaretVisible(Font.PixelsPerInch);
    Invalidate;
  end
  else
    { Not while a text selection is being dragged: that gesture began on text and keeps the
      I-beam until the release, even out over the widget. A drag that began on the widget
      (TTyTrackEdit's slider) does not reach here, so it keeps the arrow the same way. }
    SetTrailingArrow(TrailingShowsArrow and PointInWidget(X, Y));
end;

procedure TTyCustomEdit.MouseLeave;
begin
  inherited MouseLeave;
  SetTrailingArrow(False);
end;

procedure TTyCustomEdit.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FMouseSelecting := False;
    { First left click of this focus visit selects everything (LCL customedit.inc:520-531).
      On MouseUp, not MouseDown, so a click-and-DRAG keeps the range the user swept out --
      selecting all on the press would throw that away before the drag even starts. }
    if FAutoSelect and not FAutoSelected then
      if HasSelection then
        FAutoSelected := True   // a drag-select is this visit's first click (#156)
      else
      begin
        SelectAll;
        if SelText = FText then FAutoSelected := True;
      end;
  end;
end;

procedure TTyCustomEdit.InjectKey(const AChar: TUTF8Char);
var
  Before, After, TextBefore, Ch: string;
  APPI: Integer;
begin
  if UserInputLocked then Exit;
  if (AChar = '') or (AChar[1] < #32) then Exit;
  // NumbersOnly: reject any non-digit input (LCL TEdit.NumbersOnly = digits 0-9).
  if FNumbersOnly and ((Length(AChar) <> 1) or (AChar[1] < '0') or (AChar[1] > '9')) then
    Exit;
  // CharCase: transform the inserted char on input.
  Ch := ApplyCharCase(AChar);
  // At cap with no selection: block before pushing an undo step (no state change).
  if (FMaxLength > 0) and (not HasSelection) and (UTF8Length(FText) >= FMaxLength) then Exit;
  TextBefore := FText;
  BeginUndoStep(uskTyping);
  // Replace selection if any (suppress the inner DeleteSelection's own step:
  // the snapshot we just took covers the whole replace-via-typing operation).
  // FSuspendUndo also suppresses the inner DeleteSelection's OnChange — this op
  // fires OnChange once at the end (selection-replace = a single change).
  if HasSelection then
  begin
    FSuspendUndo := True;
    try
      DeleteSelection;
    finally
      FSuspendUndo := False;
    end;
  end;
  // Subclass filter runs AFTER the selection is removed, so it sees the residual FText + FCaret
  // (the insert point) — a valid '-' / '.' typed to REPLACE a selection is therefore accepted.
  Ch := FilterInsert(Ch);
  if Ch = '' then
  begin
    if FText <> TextBefore then DoChange;   // the selection was deleted even though the key is rejected
    Exit;
  end;
  if (FMaxLength > 0) and (UTF8Length(FText) >= FMaxLength) then
  begin
    // At cap after deleting the selection: text changed (selection removed) even
    // though the new char can't be inserted — still notify once.
    if FText <> TextBefore then DoChange;
    Exit;
  end;
  Before := UTF8Copy(FText, 1, FCaret);
  After  := UTF8Copy(FText, FCaret + 1, UTF8Length(FText) - FCaret);
  FText  := Before + Ch + After;
  Inc(FCaret, UTF8Length(Ch));   // advance by CODEPOINTS, not 1: Qt/GTK IME can deliver a multi-codepoint commit
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  EnsureCaretVisible(APPI);
  ResetCaretBlink;
  Invalidate;
  DoChange;
end;

procedure TTyCustomEdit.InjectBackspace;
var
  Len: Integer;
  Before, After: string;
  APPI: Integer;
begin
  if UserInputLocked then Exit;
  if HasSelection then
  begin
    DeleteSelection;
    Exit;
  end;
  if FCaret = 0 then Exit;
  BeginUndoStep(uskBackspace);
  Len    := UTF8Length(FText);
  Before := UTF8Copy(FText, 1, FCaret - 1);
  After  := UTF8Copy(FText, FCaret + 1, Len - FCaret);
  FText  := Before + After;
  Dec(FCaret);
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  ResetCaretBlink;
  Invalidate;
  DoChange;
end;

procedure TTyCustomEdit.InjectDelete;
var
  Len: Integer;
  Before, After: string;
  APPI: Integer;
begin
  if UserInputLocked then Exit;
  if HasSelection then
  begin
    DeleteSelection;
    Exit;
  end;
  Len := UTF8Length(FText);
  if FCaret >= Len then Exit;  // no-op at end
  BeginUndoStep(uskDelete);
  Before := UTF8Copy(FText, 1, FCaret);
  After  := UTF8Copy(FText, FCaret + 2, Len - FCaret - 1);
  FText  := Before + After;
  // caret stays; collapse anchor
  FSelAnchor := FCaret;
  InvalidateWidthCache;
  APPI := Font.PixelsPerInch;
  ClampScrollX(APPI);
  EnsureCaretVisible(APPI);
  ResetCaretBlink;
  Invalidate;
  DoChange;
end;

function TTyCustomEdit.AskTypedKey(var UTF8Key: TUTF8Char): Boolean;
begin
  inherited UTF8KeyPress(UTF8Key);   // OnUTF8KeyPress
  Result := (UTF8Key <> '') and TyAskKeyPress(Self, UTF8Key);   // OnKeyPress
end;

procedure TTyCustomEdit.UTF8KeyPress(var UTF8Key: TUTF8Char);
var
  imeFull: string;
begin
  if not IsEnabled then Exit;
  { GTK3: the backend truncated this commit into a TUTF8Char on its way here. The whole
    string is still pending in the widgetset, so take it and insert THAT instead. Returns ''
    on every other widgetset and whenever nothing was truncated, so the normal path below is
    untouched. }
  imeFull := TyImeTakeCommit(UTF8Key);
  if imeFull <> '' then
  begin
    HandleImeCommit(imeFull);
    UTF8Key := '';   // consumed: stop the truncated copy being inserted as well
    Exit;
  end;
  inherited UTF8KeyPress(UTF8Key);
  if not TyAskKeyPress(Self, UTF8Key) then Exit;   { #150: OnKeyPress before it goes in }
  InjectKey(UTF8Key);
  if TyKeyPressAsked(UTF8Key) then UTF8Key := '';
end;

{ Insert a FULL input-method commit (Qt6 path). LCL's UTF8KeyPress caps a commit at TUTF8Char
  (String[7], ~2 CJK chars); our Qt event filter (tyControls.QtWS) bypasses that and calls this with
  the whole commitString. Mirrors Paste: one undo step, replace any selection, strip CR/LF, fire
  OnChange once. }
procedure TTyCustomEdit.HandleImeCommit(const ACommitUtf8: string);
var
  TextBefore, Filtered: string;
  i: Integer;
begin
  if UserInputLocked or not IsEnabled then Exit;
  if ACommitUtf8 = '' then Exit;
  TextBefore := FText;
  BeginUndoStep(uskTyping);
  FSuspendUndo := True;
  try
    Filtered := '';
    for i := 1 to Length(ACommitUtf8) do
      if (ACommitUtf8[i] <> #13) and (ACommitUtf8[i] <> #10) then
        // NumbersOnly: keep only ASCII digits (CJK/other bytes are >= #128 -> dropped), matching the
        // InjectKey path so an IME commit can't bypass the digit restriction.
        if (not FNumbersOnly) or ((ACommitUtf8[i] >= '0') and (ACommitUtf8[i] <= '9')) then
          Filtered := Filtered + ACommitUtf8[i];
    if HasSelection then DeleteSelection;
    if Filtered <> '' then InjectStringAt(Filtered);
  finally
    FSuspendUndo := False;
  end;
  if FText <> TextBefore then DoChange;
end;

function TTyCustomEdit.GetImeCaretRect: TRect;
begin
  // Empty rect when not focused/painted -> the IME hook declines and Qt's default position stands.
  if (not HandleAllocated) or (not Focused) then
    Exit(Rect(0, 0, 0, 0));
  Result := FImeCaretRect;
end;

procedure TTyCustomEdit.InitializeWnd;
begin
  inherited InitializeWnd;
  // Qt6: intercept the native input method so (1) a multi-char CJK commit isn't truncated to ~2 chars
  // by LCL's TUTF8Char path and (2) the candidate window follows the caret. No-op on Win32/GTK2/Cocoa.
  TyImeUninstall(FImeHook);   // defensive: drop any prior hook if the handle is recreated
  { Own-context IME: Qt intercepts the truncating TUTF8Char path; GTK2 attaches a GtkIMContext
    because stock LCL-GTK2 delivers none. The facade picks the right one (nil where unneeded). }
  FImeHook := TyImeInstall(Self, @HandleImeCommit, @GetImeCaretRect);
end;

procedure TTyCustomEdit.DestroyWnd;
begin
  TyImeUninstall(FImeHook);
  inherited DestroyWnd;
end;

procedure TTyCustomEdit.KeyDown(var Key: Word; Shift: TShiftState);
var
  Len: Integer;
  Extending: Boolean;
  HasModifier: Boolean;
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  // Any key activity while focused makes the caret solid for one blink cycle.
  ResetCaretBlink;
  Len := UTF8Length(FText);

  { Enter commits the field. The docs said so; the code had no VK_RETURN branch and
    the unit contained no EditingDone call at all, so the one keystroke everybody uses
    to say "done with this box" did nothing -- and OnEditingDone only ever ran on focus
    loss. TTyMemo, where Enter means a newline, already handles VK_RETURN itself.
    Key is NOT swallowed: a form's Default button must still see it. }
  if (Key = VK_RETURN) and (Shift = []) then
  begin
    EditingDone;
    { #156: and with AutoSelect the text is selected again, as LCL's KeyUpAfterInterface does. }
    if FAutoSelect then
    begin
      SelectAll;
      if SelText = FText then FAutoSelected := True;
    end;
    Exit;
  end;

  { #156: the CUA keys LCL's edits answer -- Shift+Delete cuts, Shift+Insert pastes,
    Ctrl+Insert copies. Shift+Delete deleted the selection without cutting it. }
  if (Key = VK_DELETE) and (Shift = [ssShift]) then
  begin
    CutToClipboard;
    Key := 0;
    Exit;
  end;
  if (Key = VK_INSERT) and (Shift = [ssShift]) then
  begin
    PasteFromClipboard;
    Key := 0;
    Exit;
  end;
  if (Key = VK_INSERT) and (Shift = [ssCtrl]) then
  begin
    CopyToClipboard;
    Key := 0;
    Exit;
  end;

  // Ctrl+A / Meta+A -- never with Alt: AltGr is Ctrl+Alt (#150, TyIsShortcutShift)
  if (Key = VK_A) and TyIsShortcutShift(Shift) then
  begin
    SelectAll;
    Key := 0;
    Exit;
  end;

  // Ctrl+C / Meta+C
  if (Key = VK_C) and TyIsShortcutShift(Shift) then
  begin
    CopyToClipboard;
    Key := 0;
    Exit;
  end;

  // Ctrl+X / Meta+X
  if (Key = VK_X) and TyIsShortcutShift(Shift) then
  begin
    CutToClipboard;
    Key := 0;
    Exit;
  end;

  // Ctrl+V / Meta+V
  if (Key = VK_V) and TyIsShortcutShift(Shift) then
  begin
    PasteFromClipboard;
    Key := 0;
    Exit;
  end;

  // Redo: Ctrl/Cmd+Shift+Z OR Ctrl+Y. Check redo BEFORE undo so the Shift+Z
  // variant is not swallowed by the plain Ctrl+Z branch below.
  if ( (Key = VK_Z) and TyIsShortcutShift(Shift) and (ssShift in Shift) )
     or ( (Key = VK_Y) and TyIsShortcutShift(Shift) ) then
  begin
    if not UserInputLocked then Redo;   // #156: as the context menu, nothing on a read-only edit
    Key := 0;
    Exit;
  end;

  // Undo: Ctrl/Cmd+Z (no Shift)
  if (Key = VK_Z) and TyIsShortcutShift(Shift) and not (ssShift in Shift) then
  begin
    if not UserInputLocked then Undo;
    Key := 0;
    Exit;
  end;

  Extending := ssShift in Shift;
  // Modifier combos (Ctrl/Alt/Meta without Shift) on navigation keys must fall through
  HasModifier := (ssCtrl in Shift) or (ssAlt in Shift) or (ssMeta in Shift);

  case Key of
    VK_BACK:
    begin
      // Selection present -> delete selection only (no word-delete).
      // Else Ctrl/Alt -> delete previous word; otherwise delete one cp.
      if HasSelection then
        InjectBackspace
      else if (ssCtrl in Shift) or (ssAlt in Shift) then
        DeleteWordBackward
      else
        InjectBackspace;
      Key := 0;
    end;
    VK_DELETE:
    begin
      if HasSelection then
        InjectDelete
      else if (ssCtrl in Shift) or (ssAlt in Shift) then
        DeleteWordForward
      else
        InjectDelete;
      Key := 0;
    end;
    VK_LEFT:
    begin
      BreakCoalescing;  // any caret nav ends a typing-coalesce run
      if (ssAlt in Shift) or (ssCtrl in Shift) then
      begin
        // Word-wise left: Alt+Left (macOS Option) or Ctrl+Left (Win/Linux).
        // Extending keeps the anchor and moves only the caret to the previous
        // word boundary; otherwise collapse selection. (Cmd/ssMeta falls through.)
        { Word-wise movement stays LOGICAL: a word is a run of codepoints, not a run of
          glyphs, and there is no visual definition of "the previous word" that survives an
          embedded run. Only the affinity is parked. }
        if Extending then
          FCaret := PrevWordBoundary(FCaret)
        else
        begin
          FCaret := PrevWordBoundary(FCaret);
          FSelAnchor := FCaret;
        end;
        DefaultCaretAffinity;
        EnsureCaretVisible(Font.PixelsPerInch);
        Invalidate;
        Key := 0;
      end
      else if HasModifier and not Extending then
        // remaining modifier+arrow (e.g. Cmd/Meta): do NOT consume; fall through
      else
      begin
        { In TEXT, Left and Right are VISUAL movement -- one glyph in the direction pressed,
          whatever that does to the codepoint index underneath. (In lists, grids, tabs and
          menus the same two keys are LAYOUT direction and belong to the mirroring layer,
          which is not built: plans/2026-08-04-rtl-mirroring-scope.md 6.3 item 4.)
          For text with no right-to-left run in it MoveCaretVisual is Dec(FCaret) and the
          bounds test that used to guard it, unchanged. }
        if Extending then
        begin
          // Shift held: move caret left (anchor stays)
          if MoveCaretVisual(-1, Font.PixelsPerInch) then
          begin
            EnsureCaretVisible(Font.PixelsPerInch);
            Invalidate;
          end;
        end
        else
        begin
          { No shift: if selection exists collapse to its LOGICAL start -- a selection is a
            logical range and collapsing it is not a movement through glyphs -- else move. }
          if HasSelection then
          begin
            FCaret := SelStart;
            FSelAnchor := FCaret;
            DefaultCaretAffinity;
            EnsureCaretVisible(Font.PixelsPerInch);
            Invalidate;
          end
          else if MoveCaretVisual(-1, Font.PixelsPerInch) then
          begin
            FSelAnchor := FCaret;
            EnsureCaretVisible(Font.PixelsPerInch);
            Invalidate;
          end;
        end;
        Key := 0;
      end;
    end;
    VK_RIGHT:
    begin
      BreakCoalescing;  // any caret nav ends a typing-coalesce run
      if (ssAlt in Shift) or (ssCtrl in Shift) then
      begin
        // Word-wise right: Alt+Right (macOS Option) or Ctrl+Right (Win/Linux).
        // Extending keeps the anchor and moves only the caret to the next word
        // boundary; otherwise collapse selection. (Cmd/ssMeta falls through.)
        // Logical, like its mirror in the VK_LEFT branch above.
        if Extending then
          FCaret := NextWordBoundary(FCaret)
        else
        begin
          FCaret := NextWordBoundary(FCaret);
          FSelAnchor := FCaret;
        end;
        DefaultCaretAffinity;
        EnsureCaretVisible(Font.PixelsPerInch);
        Invalidate;
        Key := 0;
      end
      else if HasModifier and not Extending then
        // remaining modifier+arrow (e.g. Cmd/Meta): do NOT consume; fall through
      else
      begin
        // Visual movement; see the VK_LEFT branch for the whole argument.
        if Extending then
        begin
          // Shift held: move caret right (anchor stays)
          if MoveCaretVisual(1, Font.PixelsPerInch) then
          begin
            EnsureCaretVisible(Font.PixelsPerInch);
            Invalidate;
          end;
        end
        else
        begin
          // No shift: if selection exists collapse to its LOGICAL end, else move
          if HasSelection then
          begin
            FCaret := SelStart + SelLength;
            FSelAnchor := FCaret;
            DefaultCaretAffinity;
            EnsureCaretVisible(Font.PixelsPerInch);
            Invalidate;
          end
          else if MoveCaretVisual(1, Font.PixelsPerInch) then
          begin
            FSelAnchor := FCaret;
            EnsureCaretVisible(Font.PixelsPerInch);
            Invalidate;
          end;
        end;
        Key := 0;
      end;
    end;
    VK_HOME:
    begin
      BreakCoalescing;  // any caret nav ends a typing-coalesce run
      { Ctrl+Home is Home in a one-line field (#156); Alt and Meta fall through. }
      if ((ssAlt in Shift) or (ssMeta in Shift)) and not Extending then
        // modifier+home: fall through
      else
      begin
        { Home and End stay LOGICAL -- codepoint 0 and the last codepoint, wherever the
          bidirectional algorithm happened to draw them (6.3 item 3 of the mirroring scope
          note). Only the affinity is visual: the caret at the start of the text stands
          against the character AFTER it, which is what makes it land on that glyph's
          leading edge rather than on the far end of whatever run reaches index 0. }
        FCaretAfterPrev := False;
        if Extending then
        begin
          FCaret := 0;
          EnsureCaretVisible(Font.PixelsPerInch);
          Invalidate;
        end
        else
        begin
          FCaret := 0;
          FSelAnchor := 0;
          EnsureCaretVisible(Font.PixelsPerInch);
          Invalidate;
        end;
        Key := 0;
      end;
    end;
    VK_END:
    begin
      BreakCoalescing;  // any caret nav ends a typing-coalesce run
      if ((ssAlt in Shift) or (ssMeta in Shift)) and not Extending then   // Ctrl+End: see Home
        // modifier+end: fall through
      else
      begin
        // Logical, like Home; the caret at the end of the text stands after the last one.
        DefaultCaretAffinity;
        if Extending then
        begin
          FCaret := Len;
          EnsureCaretVisible(Font.PixelsPerInch);
          Invalidate;
        end
        else
        begin
          FCaret := Len;
          FSelAnchor := Len;
          EnsureCaretVisible(Font.PixelsPerInch);
          Invalidate;
        end;
        Key := 0;
      end;
    end;
  end;
end;

procedure TTyCustomEdit.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, SelStyle: TTyStyleSet;
  ContentRect, BandRect, CaretRect: TRect;
  Widths: TTyIntArray;
  X1, X2, CaretX, AOff: Integer;
  RunIdx, SelA, SelB, Swap: Integer;
  CaretH, CaretMidY: Integer;
  BandFill: TTyFill;
  BandColor: TTyColor;
  EffSize: Integer;
  TextClipRight: Integer;
  HintColor: TTyColor;
  Reserve, LeadReserve: Integer;
  OldClip: TRect;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    EffSize := EffectiveFontSize(S);
    ContentRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    DrawFrame(P, ContentRect, S);
    // Inset content by all four padding sides
    ContentRect := Rect(
      ContentRect.Left   + P.Scale(S.Padding.Left),
      ContentRect.Top    + P.Scale(S.Padding.Top),
      ContentRect.Right  - P.Scale(S.Padding.Right),
      ContentRect.Bottom - P.Scale(S.Padding.Bottom)
    );
    // Reserve a trailing-widget zone on the right (Reserve=0 for a plain edit -> unchanged).
    Reserve := RightReserve(APPI);
    ContentRect.Right := ContentRect.Right - Reserve;
    // ...and a leading one on the left (#334; LeadReserve=0 for a plain edit -> unchanged).
    LeadReserve := LeftReserve(APPI);
    ContentRect.Left := ContentRect.Left + LeadReserve;
    { #369: a drop zone is the field's inset on its side itself, so that side's padding is not
      taken twice -- the same insets TextStartX and TextRightInset give the scroll, the caret
      and the alignment. }
    if (Reserve > 0) and RightReserveIsInset then
      ContentRect.Right := ContentRect.Right + P.Scale(S.Padding.Right);
    if (LeadReserve > 0) and LeftReserveIsInset then
      ContentRect.Left := ContentRect.Left - P.Scale(S.Padding.Left);

    // Horizontal alignment offset: shifts the text-start / caret / selection
    // band right by AOff under taCenter/taRightJustify (0 when left-aligned or
    // when the text overflows and scroll governs). DrawText stays left-justified
    // so this single offset keeps glyphs, caret and band geometry in lock-step.
    AOff := AlignOffset(APPI);

    // 1. Selection band (drawn before text so glyphs appear on top)
    { HideSelection (TEdit's default True): no band while unfocused -- the selection itself is
      untouched, only its paint. Gated on the same Focused the caret below uses, so the two can
      never disagree about which edit on the form is the live one. }
    if HasSelection and (Focused or not FHideSelection) then
    begin
      // Band color comes from the TyTextSelection typeKey (accent-tinted via
      // --selection = alpha(accent,0.30)), keeping it theme-overridable and
      // matching selected list rows.
      SelStyle := ActiveController.Model.ResolveStyle('TyTextSelection', '', []);
      BandColor := SelStyle.Background.Color;
      BandFill := Default(TTyFill);
      BandFill.Kind := tfkSolid;
      BandFill.Color := BandColor;

      EnsureBidiLayout(APPI);
      if FBidiActive then
      begin
        { A selection is a LOGICAL range, and a logical range that crosses a direction
          boundary is not one rectangle on screen. Selecting "ab" plus the first letter of
          an embedded Hebrew word highlights the "ab" and that letter -- with the SECOND
          Hebrew letter, which is not selected, drawn in the gap between them. One band
          spanning the lot would be telling the user they had selected it.
          So: one band per run, over the part of the run the selection actually covers. }
        for RunIdx := 0 to High(FBidiRuns) do
        begin
          SelA := SelStart;
          if SelA < FBidiRuns[RunIdx].First then SelA := FBidiRuns[RunIdx].First;
          SelB := SelStart + SelLength;
          if SelB > FBidiRuns[RunIdx].Last then SelB := FBidiRuns[RunIdx].Last;
          if SelA >= SelB then Continue;
          X1 := BidiRunEdgeX(RunIdx, SelA);
          X2 := BidiRunEdgeX(RunIdx, SelB);
          // Inside a right-to-left run the later codepoint is the SMALLER x.
          if X2 < X1 then begin Swap := X1; X1 := X2; X2 := Swap; end;
          X1 := ContentRect.Left + AOff + X1 - FScrollX;
          X2 := ContentRect.Left + AOff + X2 - FScrollX;
          if X1 < ContentRect.Left then X1 := ContentRect.Left;
          if X2 > ContentRect.Right then X2 := ContentRect.Right;
          if X1 < X2 then
            P.FillBackground(Rect(X1, ContentRect.Top, X2, ContentRect.Bottom), BandFill, 0);
        end;
      end
      else
      begin
        Widths := MeasureCodepointWidths(APPI);
        // Apply scroll + alignment offset: shift band left by FScrollX, right by AOff
        X1 := ContentRect.Left + AOff + Widths[SelStart] - FScrollX;
        X2 := ContentRect.Left + AOff + Widths[SelStart + SelLength] - FScrollX;
        // Clamp to content rect
        if X1 < ContentRect.Left then X1 := ContentRect.Left;
        if X2 > ContentRect.Right then X2 := ContentRect.Right;
        if X1 < X2 then
        begin
          BandRect := Rect(X1, ContentRect.Top, X2, ContentRect.Bottom);
          P.FillBackground(BandRect, BandFill, 0);
        end;
      end;
    end;

    // 2. Draw text (on top of selection band) — use EffSize to match measurement
    // Shift the text rect left by FScrollX so the content scrolls; Right is
    // clamped just inside the border so glyphs (incl. their antialias fringe)
    // never paint over the right padding or border strip.
    // When no text is entered and a hint is set, draw the hint in a dim color.
    if (FText = '') and (FTextHint <> '') then
    begin
      HintColor := ActiveController.Model.ResolveStyle('TyTextHint', '', []).TextColor;
      P.DrawText(ContentRect, FTextHint, S.FontName, EffSize, S.FontWeight,
        HintColor, FAlignment, tlCenter, True);   // where the text will be (#156)
    end
    else
    begin
      if FScrollX > 0 then
      begin
        if Length(Widths) = 0 then
          Widths := MeasureCodepointWidths(APPI);
        TextClipRight := ContentRect.Right;
        if (tpBorderColor in S.Present) and (S.BorderWidth > 0) then
          TextClipRight := TextClipRight - P.Scale(S.BorderWidth);
        { #338. The scroll moves the text's rectangle left of the text area, and the text is
          clipped to its rectangle only -- so the glyph the left edge cuts was drawn over the
          left padding, the border and a leading widget. Held to the text area as well. The
          painter's layer is in raster pixels (Dev). An unscrolled line starts at the text area
          and is drawn as it always was. }
        OldClip := P.Bitmap.ClipRect;
        P.Bitmap.ClipRect := TRect.Intersect(OldClip,
          P.Dev(Rect(ContentRect.Left, ContentRect.Top, TextClipRight, ContentRect.Bottom)));
        try
          P.DrawText(
            Rect(ContentRect.Left - FScrollX, ContentRect.Top,
                 TextClipRight,
                 ContentRect.Bottom),
            DisplayText, S.FontName, EffSize, S.FontWeight,
            S.TextColor, taLeftJustify, tlCenter, False);  // clip+scroll, never ellipsize
        finally
          P.Bitmap.ClipRect := OldClip;
        end;
      end
      else
        P.DrawText(
          Rect(ContentRect.Left + AOff, ContentRect.Top,
               ContentRect.Right, ContentRect.Bottom),
          DisplayText, S.FontName, EffSize, S.FontWeight,
          S.TextColor, taLeftJustify, tlCenter, False);  // clip+scroll, never ellipsize
    end;

    // 3. Caret (only when focused, no selection, and blink-visible)
    if Focused and not HasSelection and FCaretVisible then
    begin
      // Apply scroll + alignment offset to caret position. CaretDrawX is the prefix sum for
      // left-to-right text and the reordered position otherwise, so this one line is both.
      CaretX := CaretDrawX(APPI) + AOff - FScrollX;
      // Caret height tracks the TEXT (font line height), vertically centered on the content
      // rect — NOT the box height. The text is drawn tlCenter in ContentRect, so its centre is
      // ContentRect's centre; sizing the caret to the measured line height keeps it the same
      // height as the glyphs whether the box is taller OR shorter than the text (e.g. the tree's
      // inline-edit overlay, whose box is the row height, leaves ContentRect shorter than the font
      // and previously yielded a stunted half-height caret).
      CaretH := P.MeasureText('Ag', S.FontName, EffSize, S.FontWeight).cy;
      CaretMidY := (ContentRect.Top + ContentRect.Bottom) div 2;
      CaretRect := Rect(CaretX, CaretMidY - CaretH div 2,
        CaretX + P.Scale(1), CaretMidY - CaretH div 2 + CaretH);
      P.FillBackground(CaretRect, Default(TTyFill), 0);
      P.StrokeBorder(CaretRect, 0, 1, S.TextColor);
      if not EqualRect(FImeCaretRect, CaretRect) then
      begin
        FImeCaretRect := CaretRect;   // cache for the IME candidate-window query
        TyImeUpdateCaret;           // Qt6: re-query so the candidate follows the caret (no-op elsewhere)
      end;
    end;

    // 4. Trailing widget (URL open button, combo drop arrow, …) in the reserved right zone.
    if Reserve > 0 then
      PaintTrailing(P, TyTrailingZone(Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top),
        Reserve, P.Scale(S.Padding.Top), P.Scale(S.Padding.Bottom)), S);
    // 5. Leading widget (#334: an edit button laid out on the left) in the reserved left zone.
    if LeadReserve > 0 then
      PaintLeading(P, TyLeadingZone(Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top),
        LeadReserve, P.Scale(S.Padding.Top), P.Scale(S.Padding.Bottom)), S);

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomEdit.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
