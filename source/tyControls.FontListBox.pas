unit tyControls.FontListBox;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Forms,
  tyControls.Types, tyControls.Painter, tyControls.StyleModel, tyControls.Base,
  tyControls.ListBox, tyControls.FontComboBox;

type
  { A list box of installed font families, each row drawn IN ITS OWN typeface (via the
    TTyListBox.PaintItemContent hook + the shared TyDrawFontRow). The list-box sibling of
    TTyFontComboBox. Populated from Screen.Fonts, less the vertical "@" variants
    (TyGetFontFamilies); SelectedFont is the chosen family. }
  TTyCustomFontListBox = class(TTyCustomListBox)
  private
    FFixedPitchOnly: Boolean;
    FStreamedFont: string;   // #152: the family a form file names, found in Loaded
    function GetSelectedFont: string;
    procedure SetSelectedFont(const AValue: string);
    procedure SetFixedPitchOnly(AValue: Boolean);
    procedure ReadSelectedFont(Reader: TReader);
    procedure WriteSelectedFont(Writer: TWriter);
  protected
    { #152: the chosen family is saved by NAME, as 'SelectedFont'. ItemIndex alone was a row
      number, and another machine's list put another font there. }
    procedure DefineProperties(Filer: TFiler); override;
    procedure PaintItemContent(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
    procedure Loaded; override;
    { No virtual mode: the list fills Items with the installed families itself. }
    function AllowsVirtualStyle: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure RefreshFonts;
    property SelectedFont: string read GetSelectedFont write SetSelectedFont;
    { List only the families the system reports as fixed-pitch -- see
      TTyCustomFontComboBox.FixedPitchOnly. }
    property FixedPitchOnly: Boolean read FFixedPitchOnly write SetFixedPitchOnly default False;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property ItemIndex default 0;
  end;

  { TTyFontListBox publishes TTyCustomFontListBox's properties; everything lives in TTyCustomFontListBox. }
  TTyFontListBox = class(TTyCustomFontListBox)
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
    property Items;
    property ItemIndex;
    property MultiSelect;
    property ExtendedSelect;
    property Sorted;
    property ItemHeight;
    property ScrollWidth;
    property ScrollBarAutoHide;
    property TopIndex;
    property OnChange;
    property OnSelectionChange;
    property Align;
    property Anchors;
    property FixedPitchOnly;
  end;

implementation

uses Math, tyControls.FontFamilies;

constructor TTyCustomFontListBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { This machine's fonts are not written into the form file -- see TTyCustomFontComboBox.Create. }
  FItemsStreamed := False;
  RefreshFonts;
end;

function TTyCustomFontListBox.AllowsVirtualStyle: Boolean;
begin
  Result := False;
end;

procedure TTyCustomFontListBox.Loaded;
var
  keep: string;
begin
  inherited Loaded;
  { This machine's fonts again, for a form that still carries another machine's list, with the
    chosen family found by NAME: its row number is different on every machine, and a family this
    machine lacks leaves nothing selected rather than whatever font now sits at that row. }
  if FStreamedFont <> '' then keep := FStreamedFont else keep := SelectedFont;
  FStreamedFont := '';
  TyGetFontFamilies(Items, FFixedPitchOnly);
  ItemIndex := Items.IndexOf(keep);
end;

procedure TTyCustomFontListBox.DefineProperties(Filer: TFiler);
var
  has: Boolean;
begin
  inherited DefineProperties(Filer);
  if Filer.Ancestor is TTyCustomFontListBox then
    has := SelectedFont <> TTyCustomFontListBox(Filer.Ancestor).SelectedFont
  else
    has := SelectedFont <> '';
  Filer.DefineProperty('SelectedFont', @ReadSelectedFont, @WriteSelectedFont, has);
end;

procedure TTyCustomFontListBox.ReadSelectedFont(Reader: TReader);
begin
  FStreamedFont := Reader.ReadString;
end;

procedure TTyCustomFontListBox.WriteSelectedFont(Writer: TWriter);
begin
  Writer.WriteString(SelectedFont);
end;

procedure TTyCustomFontListBox.RefreshFonts;
begin
  Items.BeginUpdate;
  try
    Items.Clear;
    TyGetFontFamilies(Items, FFixedPitchOnly);
  finally
    Items.EndUpdate;
  end;
  if Items.Count > 0 then ItemIndex := 0;
end;

procedure TTyCustomFontListBox.SetFixedPitchOnly(AValue: Boolean);
var keep: string; idx: Integer;
begin
  if FFixedPitchOnly = AValue then Exit;
  FFixedPitchOnly := AValue;
  { While a form is being read, Loaded fills the list once, with the final value. }
  if csLoading in ComponentState then Exit;
  { Same as the combo box: refilled in place (not RefreshFonts, which picks the first row) and
    the chosen family found again by NAME -- still listed stays chosen, gone leaves nothing
    selected, nothing selected stays so. The index is re-pinned silently; OnChange /
    OnSelectionChange fire once, and only when the chosen family actually changed. }
  keep := SelectedFont;
  TyGetFontFamilies(Items, FFixedPitchOnly);
  if keep <> '' then idx := Items.IndexOf(keep) else idx := -1;
  SetItemIndexSilent(idx);
  if (idx >= 0) and ((idx < TopIndex) or (idx >= TopIndex + Math.Max(1, VisibleRows))) then
    TopIndex := idx;   // the chosen row in view, as selecting it would have done
  UpdateScrollBar;
  Invalidate;
  if SelectedFont <> keep then DoSelectionChange(False);
end;

procedure TTyCustomFontListBox.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
begin
  TyDrawFontRow(P, ARowRect, Items[AIndex], AStyle, ResolveFontSize(AStyle), RtlRowLayout);   // #153
end;

function TTyCustomFontListBox.GetSelectedFont: string;
begin
  if (ItemIndex >= 0) and (ItemIndex < Items.Count) then
    Result := Items[ItemIndex]
  else
    Result := '';
end;

procedure TTyCustomFontListBox.SetSelectedFont(const AValue: string);
var idx: Integer;
begin
  idx := Items.IndexOf(AValue);
  if idx >= 0 then ItemIndex := idx;
end;

end.
