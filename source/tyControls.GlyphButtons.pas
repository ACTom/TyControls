unit tyControls.GlyphButtons;
{$mode objfpc}{$H+}

{ Glyph command buttons — three themed buttons that pair an icon-font glyph (from
  a TTyIconFont) with the button caption, built on top of TTyCustomButton:

    TTyGlyphButton          glyph-LEFT: a compact command button (icon + caption
                            side by side), default ~96x30.
    TTyGlyphContainerButton glyph-TOP: a large ribbon-style button (big icon over
                            caption), default ~72x64 with a larger default glyph.
    TTySpeedButton          a flat/toolbar toggle button (glyph-left), groupable
                            by GroupIndex like a classic TSpeedButton.

  All three descend from TTyCustomButton and ONLY override DrawContent (plus Click/Create
  where noted) — the frame, hover bg-fade, states, focus ring and numeric badge
  come for free and the glyph simply shares the resolved TextColor and box.

  TTyGlyphButton keeps the inherited 'TyButton' key: it IS a push button, just
  with an icon in front of the caption, so it must stay in lockstep with every
  other button. The other two do NOT — they need a different FRAME from a push
  button (a ribbon tile is borderless, a toolbar toggle is flat), which is a
  theme decision, so each owns a key (see the overrides below). Nothing else
  changes: with no rule for the new keys the base layer still inherits the
  TyButton chrome, so the default look is identical until a skin says otherwise.

  The shared base (TTyGlyphButtonBase) adds the glyph plumbing: an IconFont
  reference (nilled via FreeNotification), a GlyphName, a logical GlyphSize
  (0 = auto from the content box), a GlyphColor with a "use the theme TextColor"
  sentinel, and a protected GlyphLayout the two orientations set. DrawContent
  renders the glyph (delegating rasterization to TTyIconFont.RenderGlyph, exactly
  like TTyCharImage), places it per the layout, then calls the inherited caption
  draw in the leftover rect. With no IconFont / an unmapped glyph / no window
  handle it degrades to a plain caption button — headless-safe, never crashes.

  AutoSize (inherited from TTyCustomButton, still off by default) is taught about the
  glyph here: the plain button only knows about the caption plus the theme's padding, but
  these buttons draw a glyph too, so an AutoSize glyph button that reserved only the
  caption's width would push the caption out of the box the moment the skin grew the
  padding or the font. CalculatePreferredSize below therefore mirrors DrawContent's
  own geometry — same glyph size, same gap metric, same layout — because a preferred
  size that disagrees with the paint is worse than none at all: AutoSize would then
  report a fit while the caption still clips.

  The SIZE FLOOR (TTyButton.UpdateSizeConstraints) rides on that same measurement, so it
  needs no second geometry here: the width minimum simply IS what CalculatePreferredSize
  asks for, glyph slot and gap included. Only the HEIGHT is stated separately, in
  MeasureContentHeight below — and only for the ribbon tile, because glyph-TOP is the one layout
  that stacks the glyph on the CAPTION's axis. That axis is where the bug lived: Qt6 resolves
  a CJK caption through a fallback face whose ink is taller than the theme's --control-height
  assumed, and DrawText clips with tlCenter, so it was the BOTTOM of 新建/打开 that silently
  went missing. A hand-set Height is a request; the font and the padding decide what is
  possible. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, ImgList,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Button, tyControls.Controller, tyControls.IconFont,
  tyControls.ImageCollection, tyControls.Base,
  tyControls.Css.Values;   // TyMix: a disabled colour bar faded toward the background (#295)

const
  { Sentinel GlyphColor meaning "use the resolved theme TextColor". A fully
    transparent value ($00000000) can never be a meaningful visible glyph color,
    so it doubles as the unambiguous "not set" marker (mirrors TTyCharImage's
    TyGlyphColorDefault and the alpha=0 = "unset" idiom used across the library). }
  TyGlyphButtonColorDefault = tyTransparent;

  { Default logical gap (px) between the glyph and the caption. Scaled by PPI at
    paint time. }
  TyGlyphButtonGap = 6;

  { #229. The least an icon STACKED above or below a drawn caption is, in logical px, when
    nothing gave it a size. An icon sized from its box alone left the caption no room. }
  TyGlyphStackedMin = 16;

  { #295. The colour bar under a glyph (ShowColorBar): its height and its distance from the
    glyph, in logical px, when the theme states neither '--colorbar-height' nor
    '--colorbar-gap'. }
  TyColorBarHeight = 3;
  TyColorBarGap = 1;
  TyColorBarHeightVar = '--colorbar-height';
  TyColorBarGapVar = '--colorbar-gap';

type
  { Glyph placement relative to the caption — LCL's TButtonLayout, four ways
    (buttons.pp:42-48: blGlyphLeft, blGlyphRight, blGlyphTop, blGlyphBottom).

    glLeft and glTop shipped first, so they keep their ordinals and glRight/glBottom are
    appended: an .lfm that already carries a GlyphLayout value still reads back the same
    member. The trailing-icon look ('more ▾', a disclosure chevron) and the caption-over-icon
    tile were simply unreachable before — TyGlyphButtonSplit had no branch for either. }
  TTyGlyphLayout = (glLeft, glTop, glRight, glBottom);

  { WHICH picture a glyph button draws — the published glyph fields gathered into one value so
    they can be answered as a set. An image of the image list (Images + ImageIndex, the index
    ImageName resolves to) WINS over an icon-font glyph (IconFont + GlyphName), the same
    precedence the published properties have always had.

    This exists for GetGlyphSource (below): resolving the source became a QUESTION, asked
    per visual state, instead of field reads spread across the draw. }
  TTyGlyphSource = record
    Images: TCustomImageList;
    ImageName: string;
    { The item of Images that is drawn: ImageName's position in the list when the list knows
      the name, else the ImageIndex last written; -1 = no image. }
    ImageIndex: Integer;
    IconFont: TTyCustomIconFont;
    GlyphName: string;
    { True when the image is already the artwork of the state being painted (a tool bar's
      DisabledImages): it is drawn as it is, and not faded the way a disabled button fades the
      image of its normal list. }
    StateArt: Boolean;
  end;

  { #231. A container that gives the icon buttons on it one icon size: TTyToolBar, from the
    token --toolbar-icon-size. A glyph button asks its Parent for this whenever it measures or
    paints, so the answer is always the current one; a button's own GlyphSize wins over it. }
  ITyGlyphSizeHost = interface
    ['{28B011DC-BF00-4A95-BC85-E00BB7B694D7}']
    { The icon size for a button that has none of its own, in LOGICAL px; 0 when the
      container has none to give, and the icon is then sized from its button. AFor is the
      button that asks (nil = any of them): a container leaves a part of its own out by
      answering 0 for it -- the overflow chevron of TTyToolBarEx is a glyph button too. }
    function HostGlyphSize(AFor: TControl): Integer;
  end;

  { #234. A container that can have its icon buttons show their captions only: TTyToolBar,
    under --toolbar-display: text. Asked of the Parent like ITyGlyphSizeHost, whenever the
    button measures or paints -- so a button taken off the container is an icon button
    again with nothing to undo. }
  ITyGlyphDisplayHost = interface
    ['{6E0C5B7A-41D3-4F0E-9A52-3B8D7C1F2E64}']
    { True when AFor, a button on the container, is to draw no icon. The button keeps its
      icon all the same when it has no caption to show in its place (CanShowGlyph). }
    function HostHidesGlyph(AFor: TControl): Boolean;
  end;

  { #308. The action link of every glyph button: an action's ImageIndex reaches the button
    while the button still shows the action's image, as LCL's TToolButtonActionLink does --
    on top of the Checked / GroupIndex link a speed button needs (TTyCheckActionLink, which is
    inert for a button that has no check state). }
  TTyGlyphActionLink = class(TTyCheckActionLink)
  protected
    procedure SetImageIndex(Value: Integer); override;
  public
    function IsImageIndexLinked: Boolean; override;
  end;

  { Shared base: TTyCustomButton + an icon-font glyph placed per GlyphLayout. Usable on
    its own (it defaults to glyph-left) but primarily the parent of the three
    concrete controls below; it is NOT registered on the palette itself. }
  TTyGlyphButtonBase = class(TTyCustomButton)
  private
    FIconFont: TTyCustomIconFont;
    FGlyphName: string;
    FGlyphSize: Integer;
    FGlyphColor: TTyColor;
    FImages: TCustomImageList;
    { The list's own change notification: a list whose names or pictures change repaints the
      button and re-measures it (an image that comes or goes moves the glyph slot). }
    FImagesLink: TChangeLink;
    FImageName: string;
    { The index LAST WRITTEN through ImageIndex. It is not the icon while ImageName names one
      the list knows -- the name is (see ImageIndex) -- it is what a write asked for, kept so
      a request no list can serve yet survives, and the icon of a list that has no names. }
    FImageIndex: Integer;
    { True while an ImageIndex write has not yet been turned into an ImageName because there
      was no list to look it up in. Cleared the moment it is resolved, and by a write of
      ImageName (the later write wins), so a later list can never overwrite a name. }
    FImageIndexPending: Boolean;
    { True while TControl.SetAction runs: its ActionChange is an assignment, not a change. }
    FAssigningAction: Boolean;
    FGlyphKind: TTyGlyphKind;  { painter (vector) glyph icon source -- an alternative to a
                                  font glyph / image, for arrows and chrome that ship with the
                                  painter and need no bundled icon font. }
    FHasGlyphKind: Boolean;     { GlyphKind <> tgNone -- what CanShowGlyph and the paint ask. }
    FSpacing: Integer;
    FShowCaption: Boolean;
    { True once anything has WRITTEN ShowCaption on this button. AdoptShowCaption
      (the container default) then leaves it alone forever — see there. }
    FShowCaptionExplicit: Boolean;
    { #238. True while the container lays its buttons out as icons stacked over captions
      (AdoptCaptionRow): a stacked button then keeps the caption's line whether or not it
      draws a caption, so its icon is its neighbours' size, at its neighbours' place. }
    FCaptionRow: Boolean;
    { #295. The colour bar: shown or not, and the colour it shows (clDefault = the text
      colour of the state being painted, clNone = an empty outline). }
    FShowColorBar: Boolean;
    FColorBarColor: TColor;
    procedure SetShowColorBar(AValue: Boolean);
    procedure SetColorBarColor(AValue: TColor);
    procedure SetSpacing(AValue: Integer);
    procedure SetIconFont(AValue: TTyCustomIconFont);
    procedure SetGlyphName(const AValue: string);
    procedure SetGlyphSize(AValue: Integer);
    procedure SetGlyphColor(AValue: TTyColor);
    procedure SetImages(AValue: TCustomImageList);
    procedure SetImageName(const AValue: string);
    { FImageName := AValue without touching the index (the index-to-name path); True when it
      changed. }
    function AssignImageName(const AValue: string): Boolean;
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    function ImageIndexIsStored: Boolean;
    { Turn a pending ImageIndex into an ImageName once a list is there to look it up in. Run
      by SetImageIndex and by SetImages -- a list arriving, the button's own fixed up after an
      .lfm is read or one a tool bar lends, is the moment a remembered index can be served. }
    procedure ResolveImageIndex;
    procedure ImagesChanged(Sender: TObject);
    procedure SetGlyphKind(AValue: TTyGlyphKind);
    procedure SetShowCaption(AValue: Boolean);
    { The glyph bitmap for ASource, ARenderPx LAYOUT px square on APainter's layer: the image
      of the list when ASource has one (in AInk where the list says an item takes the host's
      ink, faded when AGhosted), else IconFont[GlyphName] in AInk. Caller owns it; nil when
      there is nothing to draw. }
    function ResolveGlyphBitmap(APainter: TTyPainter; const ASource: TTyGlyphSource;
      ARenderPx: Integer; AInk: TTyColor; AGhosted: Boolean): TBGRABitmap;
  protected
    { The orientation this button paints in. Set once in each concrete class's
      constructor (glLeft for TTyGlyphButton/TTySpeedButton, glTop for
      TTyGlyphContainerButton); honored by DrawContent. }
    FGlyphLayout: TTyGlyphLayout;
    { THE per-state glyph-source seam. DrawContent asks this — once, with the states it is
      painting — for the picture to draw; the base answers with the published Images/
      ImageName/ImageIndex/IconFont/GlyphName and ignores AStates entirely, so every existing
      button renders exactly as before.

      It exists because per-state COLOUR is already the theme's job (a glyph takes the
      resolved TextColor, and a skin restates that per :hover/:disabled), which leaves
      per-state SHAPE — a filled icon on hover against an outline at rest, bespoke
      disabled art a tint cannot produce — as the only thing a subclass could not reach.
      Before this it had to reimplement the whole draw to get at the private fields.

      CONTRACT for an override, and it is load-bearing rather than advice: answer with a
      DIFFERENT PICTURE, never a different PRESENCE or SIZE. Whether a glyph exists at all
      (CanShowGlyph) and how much room it takes (MeasureGlyphSlot/FixedGlyphPx/
      CalculatePreferredSize) are deliberately NOT routed through here — they read the
      published fields directly, so the measured box cannot move when the pointer enters
      the control. An override that invents a glyph the published fields do not have would
      paint into a slot nothing reserved; one that withholds a glyph they DO have would
      leave a reserved slot empty. TTyToolButton's override (the bar's HotImages/
      DisabledImages) keeps the contract structurally: it only ever swaps the LIST, and only
      when the alternate really has an item for the same name or index. }
    function GetGlyphSource(AStates: TTyStateSet): TTyGlyphSource; virtual;
    { #308. The item of Images this button shows, or -1: the index ImageName resolves to,
      else the ImageIndex written -- and -1 when there is no list or the list has no such
      item. What decides whether the button has an IMAGE (HasOwnGlyph) and what is drawn. }
    function DrawnImageIndex: Integer;
    { #308. A linked action's ImageIndex (>= 0 only: an action never takes an image away)
      becomes the button's when the action is assigned, and when the form is read for a button
      that shows nothing of its own (ShowsNothingOfItsOwn). A later change of the action's
      ImageIndex follows while the button still shows the action's image; no other change of
      the action touches the image. }
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    procedure SetAction(Value: TBasicAction); override;
    { The form is read: the references Images refused in it are reported (TyImageListGuardLoaded). }
    procedure Loaded; override;
    { True when the button has no picture of its own: no image (ImageName / ImageIndex), no
      GlyphName, no GlyphKind. }
    function ShowsNothingOfItsOwn: Boolean;
    function GetActionLinkClass: TControlActionLinkClass; override;
    { The size the container this button sits on gives its icons (ITyGlyphSizeHost -- a tool
      bar's --toolbar-icon-size, #231), in logical px; 0 = none, or no such container. }
    function ContainerGlyphSize: Integer;
    { The glyph size this button was GIVEN, in logical px: its own GlyphSize, else its
      container's (ContainerGlyphSize). 0 = neither, and the glyph is then sized from the
      box. }
    function GivenGlyphSize: Integer;
    { True when this button has an icon to draw at all: a painter glyph, an image, or a
      font glyph. Whether it IS drawn is CanShowGlyph, which asks the container too. }
    function HasOwnGlyph: Boolean;
    { True when the container this button sits on has its buttons show captions only
      (ITyGlyphDisplayHost -- a tool bar under --toolbar-display: text, #234). }
    function ContainerHidesGlyph: Boolean;
    { True when the caption is really drawn beside or under the glyph: ShowCaption, and a
      caption to show. What every measurement has to agree with the paint about (#228). }
    function CaptionDrawn: Boolean;
    { True when a stacked button has a caption's line to keep: its caption is drawn, or it
      sits in a row of icons stacked over captions and draws none (#238). }
    function StackedOverCaptionLine: Boolean;
    { True for a glyph stacked above or below a caption's line that nothing gave a size: it
      takes what the box leaves over that line, and never under TyGlyphStackedMin (#229). }
    function StackedAutoGlyph: Boolean;
    { #295. The colour bar's height and its gap to the glyph (or the caption) in DEVICE px at
      APPI, from '--colorbar-height' / '--colorbar-gap' as this button reads them (its own
      StyleOverride first). The gap may be negative: the bar then rises into the icon's empty
      bottom rows. Both 0 while ShowColorBar is off. }
    procedure ColorBarMetrics(APPI: Integer; out AHeight, AGap: Integer);
    { #295. What the bar adds to the height of the glyph (or the caption) it sits under, in
      DEVICE px: its height plus its gap, never less than 0. 0 while ShowColorBar is off, which
      is what keeps a button without a bar measuring and painting as it always did. }
    function ColorBarReservePx(APPI: Integer): Integer;
    { #295. THE geometry of the content, the one routine DrawContent paints from, GlyphDrawRect
      and ColorBarRect report and the measurements mirror: inside ABox (the box the glyph and
      caption share, device px at APPI, read right to left when ARightToLeft) AGlyphSlot is the
      rect the glyph is drawn into (empty: no glyph), AGlyphInk the square the glyph's picture
      takes in it, ACaption the caption's rect (empty: no caption) and ABar the colour bar
      (empty: no bar). With a glyph the bar is as wide as AGlyphInk and right under it, and
      glyph, gap and bar are placed as one unit where the glyph alone would be; without one it
      is as wide as the caption's text and under it. }
    procedure LayoutContent(const ABox: TRect; APPI: Integer; ARightToLeft: Boolean;
      out AGlyphSlot, AGlyphInk, ACaption, ABar: TRect);
    { #295. The box RenderTo hands DrawContent for the button's present size, at APPI: the
      client rect inset by the style's padding, the vertical padding given way as RenderTo
      gives it way. }
    function PaintContentBox(APPI: Integer; const AStyle: TTyStyleSet): TRect;
    { #295. The part of the content box the glyph and the caption are laid out in. The whole
      box here; a tool button keeps its arrow zone out of it. DrawContent's callers hand it
      exactly this rect, so GlyphDrawRect and ColorBarRect lay out in the same one. }
    function GlyphArea(const AContentBox: TRect; APPI: Integer): TRect; virtual;
    { #295. Paint the colour bar into ABar in the state's AStyle. }
    procedure DrawColorBar(APainter: TTyPainter; const ABar: TRect; const AStyle: TTyStyleSet);
    { #295. A bar under the glyph in the colour the button applies (a font colour, a
      highlight): off by default. Its height and its gap to the glyph are the theme's
      '--colorbar-height' and '--colorbar-gap'. A button that never shows it measures and
      paints exactly as before. Published by TTyToolButton and TTySpeedButton. }
    property ShowColorBar: Boolean read FShowColorBar write SetShowColorBar default False;
    { #295. The bar's colour. clDefault ("automatic") is the text colour of the state being
      painted, so it follows hover, pressed and disabled as the glyph does; clNone ("no
      colour") is a 1px outline in that colour, empty inside; any other colour is filled as
      given (a system colour is resolved). Neither sentinel is ever drawn as a colour. }
    property ColorBarColor: TColor read FColorBarColor write SetColorBarColor default clDefault;
    { #232. A caption that is not drawn serves as the hint when the button has none. }
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    { Draw the glyph (if any) then the inherited caption in the leftover rect. }
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); override;
    { The gap between glyph and caption in DEVICE px at APPI: an explicit Spacing (scaled)
      when set, otherwise the theme's '--glyph-button-gap'. The ONE place that decision is
      made, because DrawContent draws with it while CalculatePreferredSize and
      MeasureContentHeight reserve for it — a preferred size that disagrees with the paint
      is worse than none at all. }
    function EffectiveGapPx(APPI: Integer): Integer;
    { The glyph square's edge in DEVICE px at APPI under AStyle, mirroring the choice
      DrawContent makes: a size the button was given (GivenGlyphSize, scaled) wins, otherwise
      auto-fit. }
    function MeasureGlyphSlot(APPI: Integer; const AStyle: TTyStyleSet): Integer;
    { The glyph's edge in DEVICE px that does NOT depend on the box, when there is really a
      glyph to draw: a size the button was given (GivenGlyphSize), or the minimum of a glyph
      stacked on a drawn caption (TyGlyphStackedMin); 0 otherwise. Deliberately NOT
      MeasureGlyphSlot: that one falls back to the AUTO square, which is derived FROM the
      content box, so feeding it into a size FLOOR would pin the control at whatever height
      it happens to have and it could never shrink again — the minimum would stop being a
      measurement and become a ratchet. An auto glyph demands nothing; it takes the box it
      is given. }
    function FixedGlyphPx(APPI: Integer): Integer;
    { A ribbon tile (glyph-TOP) stacks glyph, gap and caption down the box — exactly what
      TyGlyphButtonSplit lays out — so all three are part of the minimum HEIGHT: a shorter box
      clamps the glyph and then collapses the caption rect to nothing, which is the vertical
      twin of the clipped caption this floor exists to stop.
      Glyph-LEFT adds nothing here. Its slot displaces the caption SIDEWAYS, and that cost is
      already in CalculatePreferredSize's width; counting it again as height would quietly
      grow every tool-bar row that carries an icon. }
    function MeasureContentHeight(APPI: Integer): Integer; override;
    { The caption's width plus the theme padding (TTyButton's answer), WIDENED by the
      glyph slot — and, for glyph-left, by the gap between glyph and caption — so the
      box AutoSize asks for is the box DrawContent paints into. Width only: the
      inherited PreferredHeight of 0 is kept deliberately (see TTyButton), because a
      speed button in a tool bar must take the bar's row height, not argue for its own. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure SetGlyphLayout(AValue: TTyGlyphLayout); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { True exactly when DrawContent will really paint a glyph: an image of the list
      (Images + ImageName / ImageIndex, which wins) or a font glyph (IconFont + GlyphName).
      The preferred width may only reserve a slot the paint actually uses —
      otherwise an AutoSize button with a GlyphName but no font would sit on a
      pocket of empty space its plain-caption paint never fills.

      PUBLIC, and under LCL's name (TCustomBitBtn.CanShowGlyph, buttons.pp:214): layout code
      outside the class legitimately asks a button whether it is showing an icon — to pick a
      tool bar's row height, or to align a column of captions — and had to subclass to find
      out. LCL's takes an AWithShowMode flag for its Application.ShowButtonGlyphs mechanism;
      that mechanism does not exist here, so the parameter is OMITTED rather than accepted
      and ignored, which would be the same lie in a smaller box.

      #234: False as well on a container that shows captions only (a tool bar under
      --toolbar-display: text), for a button whose caption is drawn. }
    function CanShowGlyph: Boolean;
    { #295. Where the colour bar is painted, in client px at the button's present size; an
      empty rect when it is not shown (ShowColorBar off, or nothing to put it under). For tests
      and for hosts that line something up with it. }
    function ColorBarRect: TRect;
    { #295. The square the glyph's picture is painted in, in client px; an empty rect when no
      glyph is drawn. The colour bar is as wide as this and right under it. }
    function GlyphDrawRect: TRect;
    { Container DEFAULT for ShowCaption (TTyToolBar.ShowCaptions calls this on every
      tool it hosts). A no-op once the host has written ShowCaption on this button
      itself: a container re-applies its defaults whenever a tool joins or the flag
      changes, so pushing the value unconditionally would silently undo a per-tool
      choice — exactly the bug ApplyToButton had when it re-wrote every child's
      StyleClass on every relayout. }
    procedure AdoptShowCaption(AValue: Boolean);
    { #238. Told by a container whose row stacks every icon over a caption (TTyToolBar
      showing captions with List off, or under --toolbar-display: text-under-icon). On
      such a row an icon nobody sized is what the caption's line leaves of the button; a
      button that draws no caption -- it has none, or its host hid it -- would otherwise
      fill the whole button and stand two or three times as large beside the others. Told
      this, a stacked button keeps the line: same size, same place. It changes nothing for
      a button that is not stacked. }
    procedure AdoptCaptionRow(AValue: Boolean);
    { AutoSize: inherited from TTyCustomButton and still off by default (a designed button
      keeps the width its .lfm gave it; each final glyph button publishes it). Noted here
      only to record what it hugs HERE: the glyph
      slot and the glyph/caption gap count too, so switching to a skin with roomier
      padding — or raising GlyphSize, or a longer translated caption — lengthens the
      button instead of ellipsising its text. Every glyph property setter already ends
      in Invalidate, which is where TTyButton re-fits an auto-sized button. }
    { Icon-font source for the glyph. Nilled automatically (FreeNotification) when
      the referenced font is freed, so no dangling reference remains. }
    property IconFont: TTyCustomIconFont read FIconFont write SetIconFont;
    { The glyph name to draw (a key in IconFont.Glyphs, e.g. 'save'). Empty or
      unmapped -> no glyph, caption fills the whole content box. }
    property GlyphName: string read FGlyphName write SetGlyphName;
    { A painter vector glyph as the icon (e.g. tgArrowLeft for a nav button) -- drawn straight
      by TTyPainter.DrawGlyph, so it needs no bundled icon font. Takes precedence over
      GlyphName/ImageName once assigned; tgNone (the start value) takes it off again (#129).
      `stored FHasGlyphKind` keeps tgNone out of the .lfm, and a form saved before tgNone
      existed reads the same. }
    property GlyphKind: TTyGlyphKind read FGlyphKind write SetGlyphKind stored FHasGlyphKind;
    { Glyph edge length in LOGICAL px (scaled by PPI). 0 = auto: derive from the
      content box (the short side for glyph-top, the box height for glyph-left). }
    property GlyphSize: Integer read FGlyphSize write SetGlyphSize default 0;
    { The button's ink. TyGlyphButtonColorDefault (the default) = the theme's resolved
      TextColor for the state being painted (so the glyph matches the caption); any other value
      is that colour in every state.
      It colours what the button draws itself -- IconFont + GlyphName, GlyphKind -- entirely.
      An image from Images only takes it when the list says that item takes the host's ink
      (TTyVirtualImageList.TakesHostInk): an icon-font glyph of the list, or an image of its
      collection while the list has TintImages on. The list's own GlyphColor, when it names a
      colour, wins over this one for every item of that list. A collection image of a list
      without TintImages keeps its own colours and ignores this property, as does any image of
      a plain LCL TImageList. }
    property GlyphColor: TTyColor read FGlyphColor write SetGlyphColor default TyGlyphButtonColorDefault;
    { #308. The image list the icon comes from, as on every other control of the library: a
      TTyVirtualImageList over an image collection or an icon font (any pixel size, drawn as
      the vector or the master it is), or a plain LCL TImageList (by index; it has no names).
      An image the list really has WINS over IconFont/GlyphName; GlyphKind, once set, wins
      over both. The image keeps its own colours unless the
      list says an item takes the host's ink (a font glyph of a TTyVirtualImageList does):
      the ink is GlyphColor when set, else the theme's TextColor. A disabled button draws the
      image faded, as a list control draws a disabled row. On a TTyToolBar a button with no
      list of its own is lent the bar's. Nilled via FreeNotification.
      Typed TCustomImageList since 4.0 (it was the collection itself): a 3.x form that names
      a collection here loads with the property empty, and the designer says what to do. }
    property Images: TCustomImageList read FImages write SetImages;
    { The NAME of the item of Images to draw (TTyVirtualImageList.Names). The durable icon
      state: re-ordering the list does not change which icon the button shows. A written name
      is the whole truth: it drops any ImageIndex written before it, so '' shows no image and
      a name the list does not have shows none either (the IconFont glyph, if there is one) --
      never the item an older index pointed at. A list without names (a plain LCL TImageList)
      cannot resolve a name at all: there a non-empty ImageName shows no image, and the way to
      address that list is ImageIndex with ImageName left empty. }
    property ImageName: string read FImageName write SetImageName;
    { The item of Images by POSITION -- another spelling of ImageName on a list that has
      names: writing it looks the position up and stores the NAME, reading it reports the
      name's position. On a list without names (an LCL TImageList) the index is the icon.
      A write made before there is a list is remembered and applied when one arrives (the
      button's own, or the one a tool bar lends it), and one our list cannot name yet (an
      AutoFill list whose collection is read later in the form) becomes the name once the list
      has it. -1 clears the icon. Streams only when no name can hold the choice, so a stale
      index never overrides a name. A linked action hands over its ImageIndex when it is
      assigned (>= 0 only: an action never takes an image away), when the form is read only to
      a button that shows nothing of its own, and later changes of it follow while the button
      still shows the action's image -- see ActionChange. }
    property ImageIndex: Integer read GetImageIndex write SetImageIndex stored ImageIndexIsStored default -1;
    { Where the glyph sits relative to the caption. Public here and published by every glyph
      button, so the choice can be made in the designer and streamed — it used to be protected,
      which meant an app that wanted a trailing icon had to SUBCLASS to reach a property that
      already existed.
      Each concrete button still seeds its own (glLeft for the compact command button and the
      speed button, glTop for the ribbon tile), so nothing changes unless it is set. }
    property GlyphLayout: TTyGlyphLayout read FGlyphLayout write SetGlyphLayout default glLeft;
    { Per-instance gap between glyph and caption, in LOGICAL px.

      -1 (the default) = let the THEME decide: the gap is '--glyph-button-gap', so a skin
      retunes every glyph button at once and no pixel value is hard-coded in control code.
      0 or more = that many logical px on THIS button, so one tight icon+label button can sit
      next to an airy one without inventing a StyleClass and shipping .tycss with the app.

      DIVERGENCE, recorded rather than left to be discovered: LCL spells -1 "centre the
      glyph+caption block" (TCustomSpeedButton.Spacing, buttons.pp:433, default 4). Here -1
      means "the theme owns it", because in this library a resting visual value belongs to a
      token. A ported button that left Spacing at LCL's default of 4 therefore gets a
      literal 4px gap — the value it asked for — and only the sentinel differs. }
    property Spacing: Integer read FSpacing write SetSpacing default -1;
    { Draw the caption alongside the glyph (True, the default). False makes the button
      ICON-ONLY: the glyph re-centres in the WHOLE content box and no caption is drawn —
      what TTyToolBar.ShowCaptions = False asks of its tools.

      A button with no resolvable glyph (no Images/ImageName AND no IconFont/GlyphName)
      keeps its caption regardless: there is nothing to show in its place, so suppressing
      it would paint an empty box. That matters because the toolbar's LCL-parity default
      IS False — without this rule every caption-only tool in every app would go blank.
      ShowCaption only ever trades a caption for an icon.

      No `default` clause on purpose: `stored` mirrors TTyToolBar.ButtonHeight. An
      explicit `ShowCaption := True` must survive an .lfm round-trip, and `default True`
      would suppress writing exactly that case — the button would reload as
      not-explicit and the container would re-adopt its own value over it. }
    property ShowCaption: Boolean read FShowCaption write SetShowCaption stored FShowCaptionExplicit;
  end;

  { Compact command button: glyph on the LEFT, caption to its right. }
  TTyCustomGlyphButton = class(TTyGlyphButtonBase)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { TTyGlyphButton publishes TTyCustomGlyphButton's properties; everything lives in TTyCustomGlyphButton. }
  TTyGlyphButton = class(TTyCustomGlyphButton)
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
    property AnimationsEnabled;
    property Default;
    property Cancel;
    property Down;
    property ModalResult;
    property Alignment;
    property ShowAccelChar;
    property ShowBadge;
    property BadgeValue;
    property BadgePosition;
    property OnBadgeDisplay;
    property Caption;
    property Align;
    property Anchors;
    property IconFont;
    property GlyphName;
    property GlyphKind;
    property GlyphSize;
    property GlyphColor;
    property Images;
    property ImageName;
    property ImageIndex;
    property GlyphLayout;
    property Spacing;
    property ShowCaption;
  end;

  { Large ribbon-style button: a big glyph on TOP, caption below. }
  TTyCustomGlyphContainerButton = class(TTyGlyphButtonBase)
  protected
    { Own key: this is a ribbon TILE (glTop, GlyphSize 24, 72x64 — what
      examples/classic/ribbon drops into a TyRibbonGroup), not a push button. Borrowing
      'TyButton' resolved the tile's background/border/radius/padding from the
      same rule as a dialog OK button, so a theme author could not give tiles the
      conventional borderless, transparent-at-rest look with their own hover tint
      without flattening every button in the app. TyRibbon and TyRibbonGroup
      already own keys so a skin can restyle the ribbon band; this is that band's
      missing third key. }
    function GetStyleTypeKey: string; override;
  public
    constructor Create(AOwner: TComponent); override;
    { The tile IS the glyph-over-caption layout, so its declared default has to say so —
      otherwise the streamer writes GlyphLayout into every ribbon .lfm just to restate what
      the constructor already did. }
    property GlyphLayout default glTop;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property GlyphSize default 24;
  end;

  { TTyGlyphContainerButton publishes TTyCustomGlyphContainerButton's properties; everything lives in TTyCustomGlyphContainerButton. }
  TTyGlyphContainerButton = class(TTyCustomGlyphContainerButton)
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
    property AnimationsEnabled;
    property Default;
    property Cancel;
    property Down;
    property ModalResult;
    property Alignment;
    property ShowAccelChar;
    property ShowBadge;
    property BadgeValue;
    property BadgePosition;
    property OnBadgeDisplay;
    property Caption;
    property Align;
    property Anchors;
    property IconFont;
    property GlyphName;
    property GlyphKind;
    property GlyphSize;
    property GlyphColor;
    property Images;
    property ImageName;
    property ImageIndex;
    property GlyphLayout;
    property Spacing;
    property ShowCaption;
  end;

  { Flat/toolbar toggle button (glyph-left). Groupable like a classic
    TSpeedButton: with GroupIndex > 0 it behaves as a radio within its Parent —
    clicking presses it (Down) and releases the sibling speed buttons (any
    TTyCustomSpeedButton, a third party's too) that share the
    GroupIndex. AllowAllUp lets a click on the already-down button toggle it back
    up (so the whole group can be up). Inherits the resting :selected state via
    Down. }
  TTyCustomSpeedButton = class(TTyGlyphButtonBase, ITyActionCheckable)
  private
    FGroupIndex: Integer;
    FAllowAllUp: Boolean;
    { True while the group is releasing this button, so the AllowAllUp guard in
      SetDown -- which exists to stop the USER un-pressing the only down radio --
      does not also block the group's own bookkeeping. }
    FInGroupUpdate: Boolean;
    procedure SetGroupIndex(AValue: Integer);
    procedure SetAllowAllUp(AValue: Boolean);
    { Release (Down := False) every sibling speed button (any TTyCustomSpeedButton) in the
      same Parent that shares FGroupIndex, except Self. No-op when parentless. }
    procedure UnpressSiblings;
  protected
    { Own key: a flat toolbar TOGGLE rests flat where a push button rests framed,
      and which one it is must be the THEME's call, not app code's. Borrowing
      'TyButton' left only one lever — hand every speed button a 'speed'/'toolbar'
      StyleClass — which pushes a styling decision into every app AND is
      unreliable: TTyToolBar.ApplyToButton overwrites its children's StyleClass
      wholesale (it owns the ghost/non-ghost class), and a speed button used
      OUTSIDE a toolbar got full push-button chrome with no way for the theme to
      say otherwise. With its own key a skin can state the flat resting frame
      once, for every speed button, wherever it sits. }
    function GetStyleTypeKey: string; override;
    { #172: ITyActionCheckable -- an action's Checked and GroupIndex drive it. }
    function ActionCheckable: Boolean;
    function GetActionChecked: Boolean;
    procedure SetActionChecked(AValue: Boolean);
    function HasActionGroupIndex: Boolean;
    function GetActionGroupIndex: Integer;
    procedure SetActionGroupIndex(AValue: Integer);
    function GetActionLinkClass: TControlActionLinkClass; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    { Radio/toggle grouping. GroupIndex = 0 keeps the plain button behaviour
      (Click just fires OnClick). GroupIndex > 0 makes Click press Self and
      release same-group siblings; AllowAllUp additionally lets a click on the
      down button toggle it back up. }
    procedure Click; override;
    { Which button of THIS button's group is currently pressed, or nil when they are all up.
      Reading back the selected tool is the single most common question asked of a speed-button
      group, and the only way to ask it used to be a hand-rolled typed scan over Parent.Controls
      in every app -- the grouping code only ever walked the siblings to RELEASE them.

      SCOPE, stated because it is a real divergence: this searches the immediate PARENT, the
      same set UnpressSiblings releases and the same set LCL's UpdateExclusive broadcasts to
      (include/speedbutton.inc:479-491). LCL's own FindDownButton instead scans the whole FORM
      (include/speedbutton.inc:81-111), so it can return a button that its own grouping never
      manages. Matching our grouping is the more useful answer: everything this returns is
      something Down/Click actually keeps in step.

      Self counts -- a group of one still has a pressed member. GroupIndex = 0 means "not
      grouped", so it answers nil rather than pretending every ungrouped button is a group.

      The result is the custom class, as LCL's is (TCustomSpeedButton, buttons.pp:409): the
      group takes any speed button, a third party's TTyCustomSpeedButton descendant too, so
      the pressed member is not necessarily a TTySpeedButton. }
    function FindDownButton: TTyCustomSpeedButton;
  protected
    { Grouping belongs HERE and not only in Click: `Btn.Down := True` from code is a
      perfectly ordinary way to preselect a radio (restoring a saved toolbar mode, say),
      and with the logic in Click it left every sibling pressed too. LCL routes the same
      way -- SetDown -> UpdateExclusive (include/speedbutton.inc). }
    procedure SetDown(AValue: Boolean); override;
  public
    property GroupIndex: Integer read FGroupIndex write SetGroupIndex default 0;
    { Setting this re-evaluates the group, as LCL's does. A raw field write left the
      invariant broken in the one direction that matters: turn AllowAllUp OFF on a group
      that is currently all-up and it stays all-up -- an exclusive group with nothing
      selected -- until the user happens to click. }
    property AllowAllUp: Boolean read FAllowAllUp write SetAllowAllUp default False;
    { Back to False, matching what the constructor sets. The declared default has to agree
      with the constructed value or the streamer writes the property into EVERY .lfm that
      holds one of these (TTyCustomButton declares it True); a host that wants a focusable speed
      button still says TabStop=True and that one line streams. }
    property TabStop default False;
  end;

  { TTySpeedButton publishes TTyCustomSpeedButton's properties; everything lives in TTyCustomSpeedButton. }
  TTySpeedButton = class(TTyCustomSpeedButton)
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
    property AnimationsEnabled;
    property Default;
    property Cancel;
    property Down;
    property ModalResult;
    property Alignment;
    property ShowAccelChar;
    property ShowBadge;
    property BadgeValue;
    property BadgePosition;
    property OnBadgeDisplay;
    property Caption;
    property Align;
    property Anchors;
    property IconFont;
    property GlyphName;
    property GlyphKind;
    property GlyphSize;
    property GlyphColor;
    property Images;
    property ImageName;
    property ImageIndex;
    property GlyphLayout;
    property Spacing;
    property ShowCaption;
    property GroupIndex;
    property AllowAllUp;
    property ShowColorBar;
    property ColorBarColor;
  end;

{ Pure helper: split a content rect (device px) into a glyph rect + a caption rect
  for the given layout and glyph pixel size, separated by AGapPx.

  glLeft:   the glyph is an AGlyphPx square anchored at the LEFT and vertically centered;
            the caption takes the rest to its right, past the gap.
  glRight:  the mirror image — glyph anchored at the RIGHT, caption to its left.
  glTop:    the glyph is an AGlyphPx square anchored at the TOP and horizontally
            centered; the caption takes the rest below, past the gap.
  glBottom: the mirror image — glyph anchored at the BOTTOM, caption above it.

  AGlyphPx <= 0 (no glyph) -> the glyph rect is empty and the caption keeps the
  whole content rect. The glyph rect is clamped to the content box so an oversized
  glyph never pushes the caption to a negative-width rect. Headless-testable with
  no font. }
procedure TyGlyphButtonSplit(const AContentRect: TRect; AGlyphPx, AGapPx: Integer;
  ALayout: TTyGlyphLayout; out AGlyphRect, ACaptionRect: TRect);

{ Pure helper: the glyph rect for an ICON-ONLY button (ShowCaption = False) — an
  AGlyphPx square centred on BOTH axes in AContentRect, clamped to the box's short side
  so an oversized glyph can never overhang it.

  Deliberately NOT "TyGlyphButtonSplit with an empty caption rect": the split ANCHORS
  the glyph (left for glLeft, top for glTop) precisely because a caption follows it.
  With the caption gone that anchor leaves the icon hugging one edge and dead space
  where the text used to be, so a row of icon-only tools reads as ragged and misaligned.

  AGlyphPx <= 0 or a degenerate box -> an empty rect at the content origin (never a
  negative one). Headless-testable, no font, no painter. }
function TyGlyphButtonIconOnlyRect(const AContentRect: TRect; AGlyphPx: Integer): TRect;

{ The glyph layout mirrored for a right-to-left button: glLeft <-> glRight, the stacked
  pair untouched (up/down is not a reading direction). This is LCL's BidiAdjustButtonLayout
  (buttons.pp:700) over our four-member enum — the same table, applied to the same problem,
  so a ty glyph button and a TBitBtn put their icon on the same side of the same caption.
  AFlip = False is the identity row. }
function TyBidiFlipGlyphLayout(ALayout: TTyGlyphLayout; AFlip: Boolean): TTyGlyphLayout;

implementation

uses
  ActnList,
  tyControls.ImageDraw;   // the one image draw, name <-> index, the wrong-class guard

const
  BidiGlyphLayout: array[Boolean, TTyGlyphLayout] of TTyGlyphLayout =
  (
    ( glLeft,  glTop, glRight, glBottom ),
    ( glRight, glTop, glLeft,  glBottom )
  );

function TyBidiFlipGlyphLayout(ALayout: TTyGlyphLayout; AFlip: Boolean): TTyGlyphLayout;
begin
  Result := BidiGlyphLayout[AFlip, ALayout];
end;

procedure TyGlyphButtonSplit(const AContentRect: TRect; AGlyphPx, AGapPx: Integer;
  ALayout: TTyGlyphLayout; out AGlyphRect, ACaptionRect: TRect);
var
  cw, ch, gp, gx, gy: Integer;
begin
  cw := AContentRect.Right - AContentRect.Left;
  ch := AContentRect.Bottom - AContentRect.Top;
  // No glyph (or a degenerate box): caption keeps the whole content rect.
  if (AGlyphPx <= 0) or (cw <= 0) or (ch <= 0) then
  begin
    AGlyphRect := Rect(AContentRect.Left, AContentRect.Top, AContentRect.Left, AContentRect.Top);
    ACaptionRect := AContentRect;
    Exit;
  end;
  if AGapPx < 0 then AGapPx := 0;
  gp := AGlyphPx;
  case ALayout of
    glTop:
      begin
        // Clamp the glyph height so the caption never gets a negative height.
        if gp > ch then gp := ch;
        gx := AContentRect.Left + (cw - gp) div 2;    // horizontally centered
        AGlyphRect := Rect(gx, AContentRect.Top, gx + gp, AContentRect.Top + gp);
        ACaptionRect := Rect(AContentRect.Left, AGlyphRect.Bottom + AGapPx,
          AContentRect.Right, AContentRect.Bottom);
        // Degenerate: glyph + gap overran the box -> caption collapses (not inverts).
        if ACaptionRect.Top > ACaptionRect.Bottom then
          ACaptionRect.Top := ACaptionRect.Bottom;
      end;
    glBottom:
      begin
        if gp > ch then gp := ch;
        gx := AContentRect.Left + (cw - gp) div 2;    // horizontally centered
        AGlyphRect := Rect(gx, AContentRect.Bottom - gp, gx + gp, AContentRect.Bottom);
        ACaptionRect := Rect(AContentRect.Left, AContentRect.Top,
          AContentRect.Right, AGlyphRect.Top - AGapPx);
        // Collapse (never invert) when glyph + gap overran the box.
        if ACaptionRect.Bottom < ACaptionRect.Top then
          ACaptionRect.Bottom := ACaptionRect.Top;
      end;
    glRight:
      begin
        if gp > cw then gp := cw;
        gy := AContentRect.Top + (ch - gp) div 2;     // vertically centered
        AGlyphRect := Rect(AContentRect.Right - gp, gy, AContentRect.Right, gy + gp);
        ACaptionRect := Rect(AContentRect.Left, AContentRect.Top,
          AGlyphRect.Left - AGapPx, AContentRect.Bottom);
        if ACaptionRect.Right < ACaptionRect.Left then
          ACaptionRect.Right := ACaptionRect.Left;
      end;
  else
    // glLeft
    begin
      if gp > cw then gp := cw;
      gy := AContentRect.Top + (ch - gp) div 2;       // vertically centered
      AGlyphRect := Rect(AContentRect.Left, gy, AContentRect.Left + gp, gy + gp);
      ACaptionRect := Rect(AGlyphRect.Right + AGapPx, AContentRect.Top,
        AContentRect.Right, AContentRect.Bottom);
      if ACaptionRect.Left > ACaptionRect.Right then
        ACaptionRect.Left := ACaptionRect.Right;
    end;
  end;
end;

function TyGlyphButtonIconOnlyRect(const AContentRect: TRect; AGlyphPx: Integer): TRect;
var
  cw, ch, gp, gx, gy: Integer;
begin
  cw := AContentRect.Right - AContentRect.Left;
  ch := AContentRect.Bottom - AContentRect.Top;
  if (AGlyphPx <= 0) or (cw <= 0) or (ch <= 0) then
    Exit(Rect(AContentRect.Left, AContentRect.Top, AContentRect.Left, AContentRect.Top));
  // Clamp to the SHORT side: a square bigger than either dimension would otherwise
  // start at a negative offset and bleed outside the content box.
  gp := AGlyphPx;
  if gp > cw then gp := cw;
  if gp > ch then gp := ch;
  gx := AContentRect.Left + (cw - gp) div 2;
  gy := AContentRect.Top + (ch - gp) div 2;
  Result := Rect(gx, gy, gx + gp, gy + gp);
end;

{ TTyGlyphButtonBase }

constructor TTyGlyphButtonBase.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FGlyphSize := 0;
  FGlyphColor := TyGlyphButtonColorDefault;
  FGlyphLayout := glLeft;
  FSpacing := -1;   // sentinel: the theme's --glyph-button-gap owns the gap
  // Standalone default: a glyph button is icon + caption. Only a container (a toolbar)
  // asks for icon-only, and it does that through AdoptShowCaption.
  FShowCaption := True;
  FShowCaptionExplicit := False;
  FGlyphKind := tgNone;   // #129
  FShowColorBar := False;      // #295
  FColorBarColor := clDefault;
  FImageIndex := -1;           // #308
  FImageIndexPending := False;
  FImagesLink := TChangeLink.Create;
  FImagesLink.OnChange := @ImagesChanged;
end;

destructor TTyGlyphButtonBase.Destroy;
begin
  if FImages <> nil then FImages.UnRegisterChanges(FImagesLink);
  FreeAndNil(FImagesLink);
  inherited Destroy;
end;

{ TTyGlyphActionLink }

function TTyGlyphActionLink.IsImageIndexLinked: Boolean;
var
  b: TTyGlyphButtonBase;
begin
  Result := inherited IsImageIndexLinked and (FClient is TTyGlyphButtonBase);
  if not Result then Exit;
  b := TTyGlyphButtonBase(FClient);
  { The button follows the action only while it shows the action's image: the same index
    (TCustomAction.SetImageIndex tells its links before it takes the new value, so this compares
    with the old one). Neither having an image counts only for a button that shows nothing of
    its own -- an action that gains an index does not cover a button's font glyph. }
  Result := (b.ImageIndex = TCustomAction(Action).ImageIndex)
    and ((b.ImageIndex >= 0) or b.ShowsNothingOfItsOwn);
end;

procedure TTyGlyphActionLink.SetImageIndex(Value: Integer);
begin
  if IsImageIndexLinked then
    TTyGlyphButtonBase(FClient).ImageIndex := Value;
end;

{ A solid fill of one colour. A function of the unit because `Default(TTyFill)` cannot be
  written inside a button's method: TTyCustomButton's `Default` property shadows the
  intrinsic there (TyToolRuleFill in tyControls.ToolBar says the same). }
function ColorBarFill(AColor: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := AColor;
end;

procedure TTyGlyphButtonBase.SetShowColorBar(AValue: Boolean);
begin
  if FShowColorBar = AValue then Exit;
  FShowColorBar := AValue;
  Invalidate;   // the bar is part of the height floor: TTyButton.Invalidate re-fits
end;

procedure TTyGlyphButtonBase.SetColorBarColor(AValue: TColor);
begin
  if FColorBarColor = AValue then Exit;
  FColorBarColor := AValue;
  Invalidate;
end;

procedure TTyGlyphButtonBase.ColorBarMetrics(APPI: Integer; out AHeight, AGap: Integer);
begin
  AHeight := 0;
  AGap := 0;
  if not FShowColorBar then Exit;
  AHeight := MulDiv(StyleMetric(TyColorBarHeightVar, TyColorBarHeight), APPI, 96);
  if AHeight < 0 then AHeight := 0;
  AGap := MulDiv(StyleMetric(TyColorBarGapVar, TyColorBarGap), APPI, 96);
end;

function TTyGlyphButtonBase.ColorBarReservePx(APPI: Integer): Integer;
var
  h, g: Integer;
begin
  ColorBarMetrics(APPI, h, g);
  if h <= 0 then Exit(0);   // no bar to make room for
  Result := h + g;
  if Result < 0 then Result := 0;
end;

function TTyGlyphButtonBase.PaintContentBox(APPI: Integer; const AStyle: TTyStyleSet): TRect;
var
  pad: TRect;
  padTop, padBottom: Integer;
begin
  { RenderTo's own inset, step by step: the padding in its conversion (#331), the top and
    bottom given way (#241). }
  pad := TyButtonPaddingPx(AStyle, APPI);
  padTop := pad.Top;
  padBottom := pad.Bottom;
  FitPaddingV(ClientHeight, APPI, AStyle, padTop, padBottom);
  Result := Rect(pad.Left, padTop, ClientWidth - pad.Right, ClientHeight - padBottom);
end;

function TTyGlyphButtonBase.GlyphArea(const AContentBox: TRect; APPI: Integer): TRect;
begin
  Result := AContentBox;
end;

procedure TTyGlyphButtonBase.LayoutContent(const ABox: TRect; APPI: Integer;
  ARightToLeft: Boolean; out AGlyphSlot, AGlyphInk, ACaption, ABar: TRect);
var
  cw, ch, scaledSize, autoPx, glyphPx, gapPx, reserve, barH, barGap, inkPx, unitTop, shift,
    tw, th, x, mp: Integer;
  disp: string;
  al: TAlignment;
begin
  AGlyphSlot := Rect(ABox.Left, ABox.Top, ABox.Left, ABox.Top);
  AGlyphInk := AGlyphSlot;
  ACaption := ABox;
  ABar := AGlyphSlot;
  cw := ABox.Right - ABox.Left;
  ch := ABox.Bottom - ABox.Top;
  if (cw <= 0) or (ch <= 0) then Exit;
  ColorBarMetrics(APPI, barH, barGap);
  reserve := ColorBarReservePx(APPI);

  { The glyph's size: a size the button was given (its own GlyphSize, or its container's)
    wins; else auto-fit from the box -- the short side for the STACKED layouts, the box height
    for the SIDE-BY-SIDE ones -- less the bar that has to fit under it. MeasureGlyphSlot
    mirrors this choice; the two must not drift. }
  glyphPx := 0;
  gapPx := 0;
  if CanShowGlyph then
  begin
    gapPx := EffectiveGapPx(APPI);
    scaledSize := MulDiv(GivenGlyphSize, APPI, 96);
    if scaledSize > 0 then
      glyphPx := scaledSize
    else
    begin
      autoPx := ch - reserve;
      if FGlyphLayout in [glTop, glBottom] then
      begin
        { #229: stacked on a caption that is drawn, the glyph takes what the gap and the
          caption's line leave, and never under TyGlyphStackedMin (see MeasureGlyphSlot). }
        if StackedAutoGlyph then
        begin
          Dec(autoPx, gapPx + inherited MeasureContentHeight(APPI));
          if autoPx < MulDiv(TyGlyphStackedMin, APPI, 96) then
            autoPx := MulDiv(TyGlyphStackedMin, APPI, 96);
        end;
        if cw < autoPx then autoPx := cw;
      end;
      glyphPx := autoPx;
    end;
  end;

  if glyphPx < 1 then
  begin
    { No glyph: the caption has the box. A bar goes under the caption's text, as wide as the
      text, and the caption and the bar are centred in the box as one. }
    if barH <= 0 then Exit;   // a reserve of 0 only means the caption does not move
    ResolveCaptionText(disp, mp);
    if disp = '' then Exit;   // nothing to put a bar under
    MeasureCaption(APPI, tw, th);
    if tw > cw then tw := cw;
    if th > ch then th := ch;
    unitTop := ABox.Top + (ch - (th + reserve)) div 2;
    if unitTop < ABox.Top then unitTop := ABox.Top;
    ACaption := Rect(ABox.Left, unitTop, ABox.Right, unitTop + th);
    al := BidiFlipAlignment(Alignment, ARightToLeft);
    case al of
      taLeftJustify: x := ABox.Left;
      taRightJustify: x := ABox.Right - tw;
    else
      x := ABox.Left + (cw - tw) div 2;
    end;
    ABar := Rect(x, ACaption.Bottom + barGap, x + tw, ACaption.Bottom + barGap + barH);
    Exit;
  end;

  { MIRRORING: glyph-left becomes glyph-right, so the icon stays on the side the caption
    STARTS at. Only the split needs it -- the size decision above reads glTop/glBottom, which
    the flip never produces from a side layout and never turns into one.
    #238: a stacked button that keeps a caption's line it does not draw is split like its
    neighbours, so its icon sits over where the caption would be and not mid-button. }
  if FShowCaption or StackedOverCaptionLine then
    TyGlyphButtonSplit(ABox, glyphPx, gapPx,
      TyBidiFlipGlyphLayout(FGlyphLayout, ARightToLeft), AGlyphSlot, ACaption)
  else
  begin
    // Icon-only: the glyph owns the whole content box (centred), no caption rect at all.
    AGlyphSlot := TyGlyphButtonIconOnlyRect(ABox, glyphPx);
    ACaption := Rect(ABox.Left, ABox.Top, ABox.Left, ABox.Top);
  end;

  { The picture is rendered at the slot's SHORT side and centred in it (DrawGlyphBitmap), so
    that square is where the glyph is. }
  inkPx := AGlyphSlot.Right - AGlyphSlot.Left;
  if (AGlyphSlot.Bottom - AGlyphSlot.Top) < inkPx then inkPx := AGlyphSlot.Bottom - AGlyphSlot.Top;
  if inkPx < 1 then inkPx := 1;
  AGlyphInk.Left := AGlyphSlot.Left + ((AGlyphSlot.Right - AGlyphSlot.Left) - inkPx) div 2;
  AGlyphInk.Top := AGlyphSlot.Top + ((AGlyphSlot.Bottom - AGlyphSlot.Top) - inkPx) div 2;
  AGlyphInk.Right := AGlyphInk.Left + inkPx;
  AGlyphInk.Bottom := AGlyphInk.Top + inkPx;

  { The bar is drawn whenever it is shown and has a height. A reserve of 0 -- a gap as deep as
    the bar or deeper, tucking it into the icon's empty bottom rows -- only means the glyph
    does not move. }
  if barH <= 0 then Exit;

  { The bar is room the glyph takes with it. Stacked over or under a caption, the glyph keeps
    its end of the box and the caption gives up the room; anywhere else, glyph, gap and bar are
    one unit centred where the glyph alone was centred. }
  shift := 0;
  if reserve <= 0 then
    // nothing to make room for
  else if (FShowCaption or StackedOverCaptionLine) and (FGlyphLayout = glTop) then
  begin
    Inc(ACaption.Top, reserve);
    if ACaption.Top > ACaption.Bottom then ACaption.Top := ACaption.Bottom;
  end
  else if (FShowCaption or StackedOverCaptionLine) and (FGlyphLayout = glBottom) then
  begin
    shift := -reserve;
    Dec(ACaption.Bottom, reserve);
    if ACaption.Bottom < ACaption.Top then ACaption.Bottom := ACaption.Top;
  end
  else
  begin
    unitTop := ABox.Top + (ch - (inkPx + reserve)) div 2;
    shift := unitTop - AGlyphInk.Top;
  end;
  OffsetRect(AGlyphSlot, 0, shift);
  OffsetRect(AGlyphInk, 0, shift);
  ABar := Rect(AGlyphInk.Left, AGlyphInk.Bottom + barGap,
    AGlyphInk.Right, AGlyphInk.Bottom + barGap + barH);
end;

procedure TTyGlyphButtonBase.DrawColorBar(APainter: TTyPainter; const ABar: TRect;
  const AStyle: TTyStyleSet);
var
  r, g, b: Byte;
  c: TTyColor;
begin
  if (ABar.Right <= ABar.Left) or (ABar.Bottom <= ABar.Top) then Exit;
  { The two sentinels are answered here and never reach a colour conversion: ColorToRGB would
    read clDefault and clNone as system colours, and "automatic" or "no colour" would come out
    as some colour of the operating system's. }
  if FColorBarColor = clDefault then
    APainter.FillBackground(ABar, ColorBarFill(AStyle.TextColor), 0)
  else if FColorBarColor = clNone then
    APainter.StrokeBorder(ABar, 0, 1, AStyle.TextColor)
  else
  begin
    RedGreenBlue(ColorToRGB(FColorBarColor), r, g, b);
    c := TyRGBA(r, g, b, 255);
    { Disabled. A style that dims the whole layer (its :disabled opacity) dims the bar with the
      glyph, and that is all. A style that greys its ink instead (opacity 1 -- classic,
      adwaita...) would leave the bar in full colour beside a grey glyph: the colour is faded
      half way toward the button's background (toward transparent when it has none). }
    if not IsEnabled and not ((tpOpacity in AStyle.Present) and (AStyle.Opacity < 1)) then
    begin
      if (AStyle.Background.Kind = tfkSolid) and (TyAlphaOf(AStyle.Background.Color) > 0) then
        c := TyMix(c, AStyle.Background.Color, 50)
      else
        c := TyMix(c, TyRGBA(r, g, b, 0), 50);
    end;
    APainter.FillBackground(ABar, ColorBarFill(c), 0);
  end;
end;

function TTyGlyphButtonBase.ColorBarRect: TRect;
var
  ppi: Integer;
  slot, ink, cap: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  LayoutContent(GlyphArea(PaintContentBox(ppi, CurrentStyle), ppi), ppi, IsRightToLeft,
    slot, ink, cap, Result);
  if (Result.Right <= Result.Left) or (Result.Bottom <= Result.Top) then
    Result := Rect(0, 0, 0, 0);
end;

function TTyGlyphButtonBase.GlyphDrawRect: TRect;
var
  ppi: Integer;
  slot, cap, bar: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  LayoutContent(GlyphArea(PaintContentBox(ppi, CurrentStyle), ppi), ppi, IsRightToLeft,
    slot, Result, cap, bar);
  if slot.Right <= slot.Left then
    Result := Rect(0, 0, 0, 0);
end;

procedure TTyGlyphButtonBase.SetIconFont(AValue: TTyCustomIconFont);
begin
  if FIconFont = AValue then Exit;
  if FIconFont <> nil then
    FIconFont.RemoveFreeNotification(Self);
  FIconFont := AValue;
  if FIconFont <> nil then
    FIconFont.FreeNotification(Self);
  Invalidate;
end;

procedure TTyGlyphButtonBase.SetGlyphName(const AValue: string);
begin
  if FGlyphName = AValue then Exit;
  FGlyphName := AValue;
  Invalidate;
end;

procedure TTyGlyphButtonBase.SetGlyphKind(AValue: TTyGlyphKind);
begin
  if FGlyphKind = AValue then Exit;
  FGlyphKind := AValue;
  FHasGlyphKind := AValue <> tgNone;
  Invalidate;
end;

procedure TTyGlyphButtonBase.SetGlyphSize(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FGlyphSize = AValue then Exit;
  FGlyphSize := AValue;
  Invalidate;
end;

procedure TTyGlyphButtonBase.SetGlyphColor(AValue: TTyColor);
begin
  if FGlyphColor = AValue then Exit;
  FGlyphColor := AValue;
  Invalidate;
end;

procedure TTyGlyphButtonBase.SetImages(AValue: TCustomImageList);
begin
  { A 3.x form names an image collection here, and the reader hands it over unchecked: it is
    refused before anything treats it as a list (see TyAcceptImageList). }
  if not TyAcceptImageList(Self, TObject(AValue), 'Images') then Exit;
  if FImages = AValue then Exit;
  if FImages <> nil then
  begin
    FImages.UnRegisterChanges(FImagesLink);
    FImages.RemoveFreeNotification(Self);
  end;
  FImages := AValue;
  if FImages <> nil then
  begin
    FImages.FreeNotification(Self);
    FImages.RegisterChanges(FImagesLink);
  end;
  { A list arriving is when a remembered ImageIndex can become a name -- the button's own list
    fixed up after the .lfm was read, or the one a tool bar lends. }
  ResolveImageIndex;
  Invalidate;
end;

procedure TTyGlyphButtonBase.ImagesChanged(Sender: TObject);
begin
  { Names added, removed, re-ordered or re-drawn: the picture may differ, and an image that
    came or went moves the glyph slot -- TTyButton.Invalidate re-fits an auto-sized button. }
  if csDestroying in ComponentState then Exit;
  ResolveImageIndex;   // an index the list could not name yet may have a name now
  Invalidate;
end;

procedure TTyGlyphButtonBase.SetImageName(const AValue: string);
var
  hadIndex: Boolean;
begin
  { A written name is the whole truth: it supersedes any index written before it -- pending or
    remembered -- so '' shows no image and a name the list lacks shows none either, instead of
    the item the older index pointed at. The last write wins, and a list arriving later must not
    turn the older index into a name over this one. (ResolveImageIndex, turning an index into a
    name, goes through AssignImageName and keeps the index.) }
  FImageIndexPending := False;
  hadIndex := FImageIndex <> -1;
  FImageIndex := -1;
  if not AssignImageName(AValue) and hadIndex then Invalidate;
end;

function TTyGlyphButtonBase.AssignImageName(const AValue: string): Boolean;
begin
  Result := FImageName <> AValue;
  if not Result then Exit;
  FImageName := AValue;
  Invalidate;
end;

function TTyGlyphButtonBase.GetImageIndex: Integer;
var
  n: Integer;
begin
  { DERIVED whenever it can be: ImageName is the state, this is a view of it. That is what
    makes "set the name, read the index" and "set the index, read the name" agree without a
    precedence rule. }
  if (FImages <> nil) and (FImageName <> '') then
  begin
    n := TyImageIndexOfName(FImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  // Nothing resolvable (no list yet, no name, or a name this list does not carry) -> report
  // what was last asked for.
  Result := FImageIndex;
end;

procedure TTyGlyphButtonBase.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;   // one "no icon" value, not a range of them
  FImageIndex := AValue;
  // Mark FIRST: the request exists whether or not it can be served right now, and marking it
  // only when it can be served is how a streamed ImageIndex would silently vanish.
  FImageIndexPending := True;
  ResolveImageIndex;
  Invalidate;   // a list without names draws by this index
end;

procedure TTyGlyphButtonBase.ResolveImageIndex;
var
  n: string;
begin
  if not FImageIndexPending then Exit;   // nothing outstanding: never touch a host's ImageName
  if FImages = nil then Exit;            // still not resolvable; a list arriving retries
  { The name to keep: the index's name in the list -- '' for a list that has no names, which
    then keeps drawing by FImageIndex. -1 clears the icon, as LCL's does. }
  if FImageIndex < 0 then n := '' else n := TyImageNameOfIndex(FImages, FImageIndex);
  AssignImageName(n);   // keeps FImageIndex: it is what is drawn until a name stands for it
  { A list of ours that has no name there YET -- an AutoFill list whose collection is read later
    in the form, so it is empty when this index is fixed up -- keeps the request open: its next
    change (ImagesChanged) turns the index into the name, and the name is what is saved. A list
    without names never will, so the request is done with. }
  FImageIndexPending := (n = '') and (FImageIndex >= 0) and not TyImageIsBaked(FImages);
end;

function TTyGlyphButtonBase.ImageIndexIsStored: Boolean;
begin
  // The NAME is the durable state; the index streams only as the fallback a name cannot hold
  // -- a list with no names, or plain index-only use. When a name IS set, streaming the index
  // alongside would let a stale index clobber the name after a reorder.
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

function TTyGlyphButtonBase.DrawnImageIndex: Integer;
begin
  Result := -1;
  if FImages = nil then Exit;
  Result := GetImageIndex;
  if (Result < 0) or (Result >= TyImageCount(FImages)) then Result := -1;
end;

procedure TTyGlyphButtonBase.Loaded;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);
end;

function TTyGlyphButtonBase.ShowsNothingOfItsOwn: Boolean;
begin
  Result := (FImageName = '') and (GetImageIndex < 0) and (FGlyphName = '')
    and not FHasGlyphKind;
end;

procedure TTyGlyphButtonBase.SetAction(Value: TBasicAction);
begin
  { TControl.SetAction calls ActionChange(Value, False) for an action assigned now -- and
    DoActionChange calls the very same thing for every later change of the action (its Caption,
    Enabled, ...). The flag tells the two apart: only an assignment hands over an image. }
  FAssigningAction := True;
  try
    inherited SetAction(Value);
  finally
    FAssigningAction := False;
  end;
end;

procedure TTyGlyphButtonBase.ActionChange(Sender: TObject; CheckDefaults: Boolean);
var
  a: TCustomAction;
begin
  inherited ActionChange(Sender, CheckDefaults);
  if not (Sender is TCustomAction) then Exit;
  a := TCustomAction(Sender);
  { An action never takes an image away: its -1 has nothing to give, and only an index >= 0 is
    handed over. Assigned now, it gives that index (as LCL's TToolButton does). Read with the
    form (CheckDefaults), only to a button that shows nothing of its own -- no image, no
    GlyphName, no GlyphKind: a 3.x button drawing a font glyph, linked to an action that carries
    a menu's ImageIndex, keeps its glyph. Any other change of the action (Caption, Enabled, ...)
    gives nothing (none reaches here with today's FPC/LCL, whose TBasicAction.Change does not
    call the links; the flag keeps it so should one ever arrive), which would put the
    action's image back over one the button was given since. A change of the action's ImageIndex
    reaches the button through TTyGlyphActionLink.SetImageIndex, while it still shows the
    action's image. }
  if a.ImageIndex < 0 then Exit;
  { The button's own form being read counts as reading too: an action of a data module that is
    already loaded arrives with CheckDefaults False. }
  if CheckDefaults or (csLoading in ComponentState) then
  begin
    if ShowsNothingOfItsOwn then ImageIndex := a.ImageIndex;
  end
  else if FAssigningAction then
    ImageIndex := a.ImageIndex;
end;

function TTyGlyphButtonBase.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TTyGlyphActionLink;
end;

procedure TTyGlyphButtonBase.SetGlyphLayout(AValue: TTyGlyphLayout);
begin
  if FGlyphLayout = AValue then Exit;
  FGlyphLayout := AValue;
  { Invalidate, not just a repaint: moving the glyph from beside the caption to above it
    changes which axis the slot is spent on, so both the preferred WIDTH and the height
    floor move with it — and TTyButton.Invalidate is where an auto-sized button re-fits. }
  Invalidate;
end;

procedure TTyGlyphButtonBase.SetSpacing(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;   // one sentinel only; -2 is not a second kind of auto
  if FSpacing = AValue then Exit;
  FSpacing := AValue;
  Invalidate;   // the gap is part of the measured width (see EffectiveGapPx)
end;

function TTyGlyphButtonBase.EffectiveGapPx(APPI: Integer): Integer;
begin
  if FSpacing >= 0 then
    Result := MulDiv(FSpacing, APPI, 96)
  else
    Result := MulDiv(ActiveController.Metric('--glyph-button-gap', TyGlyphButtonGap), APPI, 96);
  if Result < 0 then Result := 0;
end;

procedure TTyGlyphButtonBase.SetShowCaption(AValue: Boolean);
begin
  // Mark BEFORE the no-change early-exit: writing the same value the container happens
  // to have pushed is still the host claiming the property, and must pin it. Without
  // that, `Tool.ShowCaption := False` on a bar whose ShowCaptions is already False
  // would silently lose the claim the moment the bar was switched back on.
  FShowCaptionExplicit := True;
  if FShowCaption = AValue then Exit;
  FShowCaption := AValue;
  Invalidate;
end;

procedure TTyGlyphButtonBase.AdoptShowCaption(AValue: Boolean);
begin
  if FShowCaptionExplicit then Exit;   // the host owns it; the container must not fight
  if FShowCaption = AValue then Exit;
  FShowCaption := AValue;
  Invalidate;
end;

procedure TTyGlyphButtonBase.AdoptCaptionRow(AValue: Boolean);
begin
  if FCaptionRow = AValue then Exit;
  FCaptionRow := AValue;
  Invalidate;
end;

function TTyGlyphButtonBase.GetGlyphSource(AStates: TTyStateSet): TTyGlyphSource;
begin
  { The base is state-BLIND on purpose: AStates is accepted and not read, so this answers
    the published source and nothing else. That is what makes the seam free — every button
    that does not override it draws the same four fields it always did. }
  Result.Images     := FImages;
  Result.ImageName  := FImageName;
  Result.ImageIndex := DrawnImageIndex;
  Result.IconFont   := FIconFont;
  Result.GlyphName  := FGlyphName;
  Result.StateArt   := False;
end;

function TTyGlyphButtonBase.ResolveGlyphBitmap(APainter: TTyPainter;
  const ASource: TTyGlyphSource; ARenderPx: Integer; AInk: TTyColor;
  AGhosted: Boolean): TBGRABitmap;
begin
  if (ASource.Images <> nil) and (ASource.ImageIndex >= 0) then
    { The image wins, drawn as every list control draws an item of the same list: at the
      layer's pixel size, in its own colours unless the list gives this item the host's ink
      (TakesHostInk), faded when ghosted unless drawn in that ink. }
    Result := TyRenderImageScaled(APainter, ASource.Images, ASource.ImageIndex, ARenderPx,
      AGhosted, AInk)
  else if ASource.IconFont <> nil then
    Result := ASource.IconFont.RenderGlyph(ASource.GlyphName, APainter.Dev(ARenderPx), AInk)
  else
    Result := nil;
end;

function TTyGlyphButtonBase.HasOwnGlyph: Boolean;
begin
  { An image counts when the list really has it: a name the list does not carry, or an index
    past its end, leaves the slot to the font glyph -- or to nothing. }
  Result := FHasGlyphKind
         or (DrawnImageIndex >= 0)
         or ((FIconFont <> nil) and (FGlyphName <> ''));
end;

function TTyGlyphButtonBase.ContainerHidesGlyph: Boolean;
var
  host: ITyGlyphDisplayHost;
begin
  Result := (Parent <> nil) and Supports(Parent, ITyGlyphDisplayHost, host)
    and host.HostHidesGlyph(Self);
end;

function TTyGlyphButtonBase.CanShowGlyph: Boolean;
begin
  // The exact negation of the condition DrawContent falls through to the plain
  // caption on — the two must never disagree about whether a glyph exists.
  Result := HasOwnGlyph;
  { #234. A container that shows captions only takes the icon away -- from a button whose
    caption IS drawn. A button with no caption, or one its host told to hide it, has
    nothing to show in the icon's place and keeps it: text only trades an icon for a
    caption, as ShowCaption = False only ever trades a caption for an icon. }
  if Result and CaptionDrawn and ContainerHidesGlyph then
    Result := False;
end;

function TTyGlyphButtonBase.MeasureGlyphSlot(APPI: Integer; const AStyle: TTyStyleSet): Integer;
var
  scaledSize, leastPx: Integer;
begin
  scaledSize := MulDiv(GivenGlyphSize, APPI, 96);
  if scaledSize > 0 then
    Result := scaledSize
  else
  begin
    { Auto (GlyphSize = 0). DrawContent derives the square from the CONTENT box — the
      client rect minus the theme's padding, the very inset RenderTo applies — so the
      measurement has to start from the same place. glyph-left takes that box's HEIGHT
      (a caption-height icon beside the text); glyph-top takes min(width, height), and
      the width we are about to ask for is at least this square plus the padding, so
      that min settles on the same number. One expression is therefore honest for both
      layouts. Height is used, not proposed: it stays whatever the layout gave us. }
    Result := ContentBoxHeight(ClientHeight, APPI, AStyle);   // #241: as RenderTo insets it
    { #295: a colour bar under the glyph takes its room out of the glyph's (LayoutContent). }
    Dec(Result, ColorBarReservePx(APPI));
    { #229. Stacked on a caption that IS drawn, the box is shared: the glyph takes what the
      gap and the caption's line leave, and never less than TyGlyphStackedMin. It used to
      take the whole box, and the caption was left with nothing to be drawn in. }
    if StackedAutoGlyph then
    begin
      Dec(Result, EffectiveGapPx(APPI) + inherited MeasureContentHeight(APPI));
      leastPx := MulDiv(TyGlyphStackedMin, APPI, 96);
      if Result < leastPx then Result := leastPx;
    end;
  end;
  if Result < 0 then Result := 0;
end;

function TTyGlyphButtonBase.ContainerGlyphSize: Integer;
var
  host: ITyGlyphSizeHost;
begin
  Result := 0;
  if (Parent <> nil) and Supports(Parent, ITyGlyphSizeHost, host) then
    Result := host.HostGlyphSize(Self);
end;

function TTyGlyphButtonBase.GivenGlyphSize: Integer;
begin
  Result := FGlyphSize;
  if Result <= 0 then Result := ContainerGlyphSize;
end;

function TTyGlyphButtonBase.CaptionDrawn: Boolean;
begin
  Result := FShowCaption and (Caption <> '');
end;

function TTyGlyphButtonBase.StackedOverCaptionLine: Boolean;
begin
  Result := (FGlyphLayout in [glTop, glBottom]) and (CaptionDrawn or FCaptionRow);
end;

function TTyGlyphButtonBase.StackedAutoGlyph: Boolean;
begin
  Result := StackedOverCaptionLine and CanShowGlyph and (GivenGlyphSize <= 0);
end;

procedure TTyGlyphButtonBase.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  disp: string;
  mp: Integer;
begin
  inherited;
  { The message is Forms.TCMHintShow; read as its LParam so this unit need not use Forms.
    LCL has put the control's own Hint in HintStr by now; a button that has one keeps it. }
  info := PHintInfo(Message.LParam);
  if (info = nil) or (info^.HintStr <> '') then Exit;
  { Only a caption the user cannot read off the button: hidden, with an icon in its place.
    A button with no icon draws its caption whatever ShowCaption says (see ShowCaption). }
  if FShowCaption or (Caption = '') or not CanShowGlyph then Exit;
  ResolveCaptionText(disp, mp);
  info^.HintStr := disp;
end;

function TTyGlyphButtonBase.FixedGlyphPx(APPI: Integer): Integer;
begin
  Result := 0;
  // No source -> DrawContent paints a plain caption; nothing to reserve for.
  if not CanShowGlyph then Exit;
  // A size the button was given: its own GlyphSize, or its container's (#231).
  Result := MulDiv(GivenGlyphSize, APPI, 96);
  { Auto: computed FROM the box, so it can never be a demand ON the box -- except the least a
    glyph stacked on a drawn caption is (#229), which is a number of its own and so no ratchet. }
  if (Result <= 0) and StackedAutoGlyph then
    Result := MulDiv(TyGlyphStackedMin, APPI, 96);
  if Result < 0 then Result := 0;
end;

function TTyGlyphButtonBase.MeasureContentHeight(APPI: Integer): Integer;
var
  gpx, lineH, gapPx, reserve: Integer;
begin
  lineH := inherited MeasureContentHeight(APPI);   // the caption's own line
  gpx := FixedGlyphPx(APPI);
  { #295: the colour bar and its gap, stacked under the glyph -- or under the caption when
    there is no glyph. 0 without a bar, so a button that shows none measures as before. }
  reserve := ColorBarReservePx(APPI);
  { glTop and glBottom are the two layouts that stack the glyph on the CAPTION's axis, so
    both owe the same height. glLeft/glRight displace the caption sideways and that cost
    already lives in the preferred WIDTH; counting it as height too would quietly grow every
    tool-bar row that carries an icon. }
  if (gpx < 1) or not (FGlyphLayout in [glTop, glBottom]) then
  begin
    Result := lineH;
    { #231. An icon size the CONTAINER gave is a statement about its rows. "Large icons" has
      to make the row tall enough for them -- otherwise the icon is fitted into the old box
      and nothing got larger -- and "small icons" with no captions has to let the row be as
      low as the icons: the line of a caption that is not drawn is not owed. A button's OWN
      GlyphSize in these layouts is still fitted into the box its host gave it, as it always
      was: a form that sets one must not find its buttons resized. }
    if (FGlyphSize <= 0) and (gpx > 0) then
    begin
      if not FShowCaption then
        Result := gpx                 // icon only: the icon is all there is to hold
      else if gpx > Result then
        Result := gpx;                // beside its caption: the taller of the two
    end;
    if reserve > 0 then
    begin
      if not CanShowGlyph then
      begin
        if Caption <> '' then Inc(Result, reserve);   // the bar under the caption's line
      end
      else if gpx + reserve > Result then
        Result := gpx + reserve;      // glyph and bar, one unit (an auto glyph gives way)
    end;
    Exit;
  end;
  Result := gpx + reserve;
  { The gap — and the caption's line beside it — are only paid for when a caption is really
    drawn: DrawContent skips the caption rect entirely when Caption is empty, exactly as the
    preferred WIDTH refuses to pay a gap to nothing. Same EffectiveGapPx the paint uses, so
    a per-instance Spacing or a skin retuning the metric moves both together.
    #228: "really drawn" includes ShowCaption -- a hidden caption used to be paid for.
    #238: in a row of icons stacked over captions the line is kept by every button, so the
    row is one height and an icon does not move when a caption comes or goes. }
  if StackedOverCaptionLine then
  begin
    gapPx := EffectiveGapPx(APPI);
    Inc(Result, gapPx + lineH);
  end;
end;

procedure TTyGlyphButtonBase.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, glyphPx, padX: Integer;
  pad: TRect;
begin
  // TTyButton contributes the caption plus the theme's horizontal padding, and leaves
  // PreferredHeight at 0 ("no preference on this axis") — both are kept as they are.
  inherited CalculatePreferredSize(PreferredWidth, PreferredHeight, WithThemeSpace);
  // No glyph source: DrawContent paints a plain centered caption over the whole content
  // rect, so the inherited width already IS the truth. Same for a slot that scales away
  // to nothing — DrawContent takes the plain path there too (glyphPx < 1).
  if not CanShowGlyph then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  glyphPx := MeasureGlyphSlot(ppi, S);
  if glyphPx < 1 then Exit;
  pad := TyButtonPaddingPx(S, ppi);   // #331: the insets RenderTo takes
  padX := pad.Left + pad.Right;
  { #228. Icon-only: DrawContent draws the glyph alone, so the glyph and the padding are the
    whole width. The caption's width used to stay in, and an auto-sized icon-only tool was
    as wide as with its caption showing. }
  if not FShowCaption then
  begin
    PreferredWidth := glyphPx + padX;
    if PreferredWidth < 1 then PreferredWidth := 1;
    Exit;
  end;
  if FGlyphLayout in [glTop, glBottom] then
  begin
    // Stacked (ribbon tile, or caption-over-icon): the glyph sits ABOVE or BELOW the
    // caption, so the two SHARE the width instead of adding up, and the gap between them is
    // vertical — it costs nothing sideways. The tile still may not be narrower than its own
    // icon plus the padding.
    if glyphPx + padX > PreferredWidth then
      PreferredWidth := glyphPx + padX;
  end
  else
  begin
    // glyph-left / glyph-right: glyph, gap and caption stand side by side exactly as
    // TyGlyphButtonSplit lays them out, so all three plus the padding is what it needs.
    Inc(PreferredWidth, glyphPx);
    // The gap is only paid for when a caption is actually drawn: DrawContent skips the
    // caption rect entirely when Caption is empty, and a pure-icon toolbar button must
    // not carry a gap to nothing (that would be a visibly off-centre glyph).
    if Caption <> '' then
      Inc(PreferredWidth, EffectiveGapPx(ppi));
  end;
  if PreferredWidth < 1 then PreferredWidth := 1;
end;

procedure TTyGlyphButtonBase.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FIconFont) then
    FIconFont := nil;
  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    { Off the list's links BEFORE the field goes: opRemove also comes from RemoveComponent, and
      then the list lives on -- a link left on it would call into this button after it is freed,
      since the destructor, finding no list, unregisters nothing. A list that is being destroyed
      still has its link table here (TCustomImageList.Destroy clears it after inherited Destroy). }
    FImages.UnRegisterChanges(FImagesLink);
    FImages := nil;
    if not (csDestroying in ComponentState) then Invalidate;
  end;
end;

procedure TTyGlyphButtonBase.DrawContent(APainter: TTyPainter;
  const AContentRect: TRect; const AStyle: TTyStyleSet);
var
  renderPx: Integer;
  glyphCol: TTyColor;
  glyphRect, inkRect, captionRect, barRect: TRect;
  glyph: TBGRABitmap;
  src: TTyGlyphSource;
begin
  { WHERE everything goes is LayoutContent's answer, the one GlyphDrawRect and ColorBarRect
    report (#295). Painter PPI, so a per-instance Spacing scales exactly as the theme metric
    did; the direction asked of the PAINTER rather than of Self: DrawContent is handed a
    painter that was armed once in RenderTo, and taking the direction from the same place the
    text did is what stops a slot and its caption from disagreeing about which way this frame
    reads. }
  LayoutContent(AContentRect, APainter.PPI, APainter.RightToLeft, glyphRect, inkRect,
    captionRect, barRect);
  { No glyph source (neither an image nor a font glyph), a degenerate box, or a slot that
    scales away to nothing: the inherited caption, over the whole content rect (plain button)
    or -- with a colour bar -- over the rect the bar leaves it. Whether a glyph EXISTS is
    decided by the published fields (CanShowGlyph, in LayoutContent), never by the per-state
    seam below -- see GetGlyphSource's contract. }
  if glyphRect.Right <= glyphRect.Left then
  begin
    inherited DrawContent(APainter, captionRect, AStyle);
    DrawColorBar(APainter, barRect, AStyle);
    Exit;
  end;

  // Glyph color: sentinel -> the theme's TextColor (matches the caption); else override.
  if FGlyphColor = TyGlyphButtonColorDefault then
    glyphCol := AStyle.TextColor
  else
    glyphCol := FGlyphColor;

  // Render at the CLAMPED glyph-rect size (TyGlyphButtonSplit may have shrunk the
  // rect to fit a small content box); rendering at the raw glyphPx would produce a
  // bitmap larger than its rect and bleed past it (negative centering offset).
  renderPx := glyphRect.Right - glyphRect.Left;
  if (glyphRect.Bottom - glyphRect.Top) < renderPx then
    renderPx := glyphRect.Bottom - glyphRect.Top;
  if renderPx < 1 then renderPx := 1;
  { WHICH picture, asked once for the states being painted — the seam a subclass overrides
    to give hover/disabled a different SHAPE (colour is already the theme's). The base
    answers the published fields, so this is the same picture it always resolved.
    The image of the list or the font glyph; nil when there is nothing to draw (an unmapped
    glyph, an unset font family), which is safe headless. }
  { A painter vector glyph is drawn straight into the slot (no bitmap round-trip); it takes
    precedence over a font/image source. pad=1 so a small toolbar slot is not eaten by the
    default 4px inset (see the glyph-slot-floor note). }
  if FHasGlyphKind then
    APainter.DrawGlyph(glyphRect, FGlyphKind, glyphCol, 2, 1)
  else
  begin
    { Rendered for the layer (Dev(renderPx) raster pixels) and centred in the slot by the
      painter, which places a glyph bitmap 1:1 on its layer (#83). A disabled button fades
      an image as a list control fades a disabled row -- unless the picture is already the
      disabled art (a tool bar's DisabledImages). The ink is glyphCol: the disabled state's
      text colour while disabled, so a glyph in the ink dims as the caption does. }
    src := GetGlyphSource(CurrentStates);
    glyph := ResolveGlyphBitmap(APainter, src, renderPx, glyphCol,
      (not IsEnabled) and not src.StateArt);
    if glyph <> nil then
    try
      APainter.DrawGlyphBitmap(glyphRect, glyph);
    finally
      glyph.Free;
    end;
  end;

  // Caption in the leftover rect. Skip when captions are off, when there's no caption,
  // or when there's no room — so a pure-icon button never asks the text path to draw
  // into an empty rect. The explicit FShowCaption test is not redundant with the empty
  // captionRect above: it states the intent at the point it takes effect, so a later
  // change to the rect maths cannot resurrect the caption by accident.
  if FShowCaption and (Caption <> '') and (captionRect.Right > captionRect.Left)
     and (captionRect.Bottom > captionRect.Top) then
    inherited DrawContent(APainter, captionRect, AStyle);
  // Last, so a negative '--colorbar-gap' lays the bar over the icon's empty bottom rows.
  DrawColorBar(APainter, barRect, AStyle);
end;

{ TTyCustomGlyphButton }

constructor TTyCustomGlyphButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FGlyphLayout := glLeft;
  Width := 96;
  Height := TyDensityHeight(ActiveController, 30);
end;

{ TTyCustomGlyphContainerButton }

function TTyCustomGlyphContainerButton.GetStyleTypeKey: string;
begin
  Result := 'TyGlyphContainerButton';
end;

constructor TTyCustomGlyphContainerButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FGlyphLayout := glTop;
  // A larger default glyph than the auto-fit, so the ribbon icon reads big even
  // with a caption below (auto-fit would otherwise shrink to leave caption room).
  FGlyphSize := 24;
  Width := 72;
  { NOT TyDensityHeight: that reads --control-height, which is the single-line FIELD height
    (38 under modern) and would make a modern tile SHORTER than its classic 64 -- the caller's
    64 is discarded, not scaled. A tile is a glyph stacked over a caption, so it gets its own
    token, the way TTySegmented does. Classic still returns 64 verbatim. }
  Height := TyDensityMetric(ActiveController, 64, '--ribbon-tile-height');
end;

{ TTyCustomSpeedButton }

function TTyCustomSpeedButton.GetStyleTypeKey: string;
begin
  Result := 'TySpeedButton';
end;

constructor TTyCustomSpeedButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { A speed button is the one button that deliberately does NOT take focus — that is the
    whole point of the classic TSpeedButton: you click the toolbar and the editor you were
    typing in keeps its caret. TTyButton turns TabStop on for push buttons, so undo it
    here: a bar of ten of these would otherwise put ten dead stops in the Tab cycle, and
    a click on one would pull focus out of whatever the command acts upon. The keyboard
    path to a speed button is its mnemonic (TyAccelRegister in TTyButton), not Tab. }
  TabStop := False;
  FGlyphLayout := glLeft;
  FGroupIndex := 0;
  FAllowAllUp := False;
  // A compact, roughly square toolbar footprint by default.
  Width := 32;
  Height := TyDensityHeight(ActiveController, 32);
end;

procedure TTyCustomSpeedButton.SetGroupIndex(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FGroupIndex = AValue then Exit;
  FGroupIndex := AValue;
  { #119, as LCL's TSpeedButton (UpdateExclusive): joining a group while pressed releases the
    group's other pressed button. }
  if Down and (FGroupIndex > 0) and not (csLoading in ComponentState) then
    UnpressSiblings;
  Invalidate;
end;

procedure TTyCustomSpeedButton.UnpressSiblings;
var
  i: Integer;
  sib: TTyCustomSpeedButton;
begin
  if Parent = nil then Exit;
  { Any speed button shares the group, a third-party TTyCustomSpeedButton descendant too. }
  for i := 0 to Parent.ControlCount - 1 do
    if (Parent.Controls[i] <> Self) and (Parent.Controls[i] is TTyCustomSpeedButton) then
    begin
      sib := TTyCustomSpeedButton(Parent.Controls[i]);
      if (sib.FGroupIndex = FGroupIndex) and sib.Down then
      begin
        sib.FInGroupUpdate := True;
        try
          sib.Down := False;
        finally
          sib.FInGroupUpdate := False;
        end;
      end;
    end;
end;

function TTyCustomSpeedButton.FindDownButton: TTyCustomSpeedButton;
var
  i: Integer;
  sib: TTyCustomSpeedButton;
begin
  Result := nil;
  if FGroupIndex <= 0 then Exit;
  if Down then Exit(Self);
  if Parent = nil then Exit;
  for i := 0 to Parent.ControlCount - 1 do
    if Parent.Controls[i] is TTyCustomSpeedButton then
    begin
      sib := TTyCustomSpeedButton(Parent.Controls[i]);
      if (sib.FGroupIndex = FGroupIndex) and sib.Down then Exit(sib);
    end;
end;

procedure TTyCustomSpeedButton.SetAllowAllUp(AValue: Boolean);
var
  i: Integer;
  anyDown: Boolean;
begin
  if FAllowAllUp = AValue then Exit;
  FAllowAllUp := AValue;
  { #119: a group's setting, as LCL's (speedbutton.inc:1118) -- the other members of the
    group take it too. }
  if (FGroupIndex > 0) and (Parent <> nil) then
    for i := 0 to Parent.ControlCount - 1 do
      if (Parent.Controls[i] <> Self) and (Parent.Controls[i] is TTySpeedButton)
         and (TTySpeedButton(Parent.Controls[i]).FGroupIndex = FGroupIndex) then
        TTySpeedButton(Parent.Controls[i]).FAllowAllUp := AValue;
  { Turning it off means "this group must always have exactly one member down". If none
    is, press Self -- it is the button the caller was configuring, so it is the least
    surprising one to become the selection. }
  if AValue or (FGroupIndex <= 0) or (Parent = nil) then Exit;
  anyDown := Down;
  if not anyDown then
    for i := 0 to Parent.ControlCount - 1 do
      if (Parent.Controls[i] is TTyCustomSpeedButton)
         and (TTyCustomSpeedButton(Parent.Controls[i]).FGroupIndex = FGroupIndex)
         and TTyCustomSpeedButton(Parent.Controls[i]).Down then
      begin
        anyDown := True;
        Break;
      end;
  if not anyDown then Down := True;
end;

procedure TTyCustomSpeedButton.SetDown(AValue: Boolean);
begin
  if (FGroupIndex > 0) and Down and (not AValue)
     and (not FAllowAllUp) and (not FInGroupUpdate) then
    Exit;   // a radio with AllowAllUp off cannot be released except by its group
  if Down = AValue then Exit;
  inherited SetDown(AValue);
  if AValue and (FGroupIndex > 0) then
    UnpressSiblings;
end;

procedure TTyCustomSpeedButton.Click;
begin
  if not IsEnabled then Exit;
  if FGroupIndex > 0 then
  begin
    if Down then
    begin
      // Already the pressed one. AllowAllUp -> a click toggles it back up (the
      // whole group may now be up); otherwise a radio stays pressed (no-op down).
      if FAllowAllUp then
        Down := False;
    end
    else
    begin
      Down := True;   // SetDown releases the siblings
    end;
  end;
  inherited Click;   // fire OnClick / ModalResult after the group state settles
end;


{ #172: an action's Checked and GroupIndex drive the speed button, as LCL's
  TSpeedButtonActionLink: GroupIndex always, Down only when it can stay down and come up again. }
function TTyCustomSpeedButton.ActionCheckable: Boolean;
begin
  Result := (FGroupIndex <> 0) and FAllowAllUp;
end;

function TTyCustomSpeedButton.GetActionChecked: Boolean;
begin
  Result := Down;
end;

procedure TTyCustomSpeedButton.SetActionChecked(AValue: Boolean);
begin
  Down := AValue;   { Down does not click }
end;

function TTyCustomSpeedButton.HasActionGroupIndex: Boolean;
begin
  Result := True;
end;

function TTyCustomSpeedButton.GetActionGroupIndex: Integer;
begin
  Result := FGroupIndex;
end;

procedure TTyCustomSpeedButton.SetActionGroupIndex(AValue: Integer);
begin
  GroupIndex := AValue;
end;

function TTyCustomSpeedButton.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TTyGlyphActionLink;   // the check link, and the ImageIndex link every glyph button has
end;

procedure TTyCustomSpeedButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited ActionChange(Sender, CheckDefaults);
  TyApplyActionChecked(Self, Sender, CheckDefaults);
end;

end.
