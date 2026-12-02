
unit recipes_window;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Types, Math, Forms, Controls, Graphics, LazUTF8, BGRABitmap,
  tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.GlyphButtons, tyControls.ComboBox, tyControls.Edit, tyControls.NumericEdit,
  tyControls.Icons.Lucide, tyControls.GridPanel, tyControls.GridCell, tyControls.Card,
  tyControls.Image, tyControls.Segmented, tyControls.Steps, tyControls.CheckListBox,
  tyControls.PageControl, tyControls.TabSheet, tyControls.Controller, recipes_data;

type
  TRecipesForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    ModeButton, BackButton: TTyGlyphButton;
    AccentPicker, CategoryPicker: TTyComboBox;
    Surface, HeaderPanel, FilterPanel, DetailHeader, DetailLayout, ShoppingHeader: TTyPanel;
    LibraryTitle, RecipeCount, DetailTitle, DetailTime, PortionsLabel, IngredientFeedback,
      RecipeIntro, StepHeading, StepBody, ShoppingTitle, ShoppingStatus, EmptyShopping: TTyLabel;
    ViewNav: TTySegmented;
    Pages: TTyPageControl;
    LibraryPage, DetailPage, ShoppingPage: TTyTabSheet;
    SearchEdit: TTyEdit;
    Shelf: TTyGridPanel;
    Cell0, Cell1, Cell2, Cell3, Cell4, Cell5: TTyGridCell;
    Card0, Card1, Card2, Card3, Card4, Card5, IngredientsCard, MethodCard, ShoppingCard: TTyCard;
    Cover0, Cover1, Cover2, Cover3, Cover4, Cover5, DetailPhoto: TTyImage;
    Open0, Open1, Open2, Open3, Open4, Open5, AddToList, PrevStep,
      NextStep, RemoveChecked: TTyButton;
    Meta0, Meta1, Meta2, Meta3, Meta4, Meta5: TTyLabel;
    ServingsEdit: TTyNumericEdit;
    IngredientsList, ShoppingList: TTyCheckListBox;
    Steps: TTySteps;
    Icons: TTyLucideIconFont;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure ModeClick(Sender: TObject);
    procedure AccentChange(Sender: TObject);
    procedure ViewChange(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure ServingsChange(Sender: TObject);
    procedure IngredientChecked(Sender: TObject);
    procedure StepChange(Sender: TObject);
    procedure StepMove(Sender: TObject);
    procedure AddIngredients(Sender: TObject);
    procedure ShoppingChecked(Sender: TObject);
    procedure RemovePurchased(Sender: TObject);
  private
    FCards: array[0..5] of TTyCard;
    FCovers: array[0..5] of TTyImage;
    FOpen: array[0..5] of TTyButton;
    FMeta: array[0..5] of TTyLabel;
    FPhotos: array[TRecipeId] of TPicture;
    FRecipes: array[TRecipeId] of TRecipe;
    FServings: array[TRecipeId] of Integer;
    FPrepared: array[TRecipeId, TFood] of Boolean;
    FShoppingAmounts: array[TFood] of Double;
    FPurchased: array[TFood] of Boolean;
    FShoppingFoods: array of TFood;
    FCurrent: TRecipeId;
    FReady, FUpdating: Boolean;
    procedure LoadRecipePhotos;
    procedure UpdateShelf;
    procedure ShowRecipe(Id: TRecipeId);
    procedure RefreshIngredients;
    procedure RefreshShopping;
    procedure UpdateShoppingStatus;
    procedure UpdateModeButton;
  public
    procedure AfterConstruction; override;
  end;

var
  RecipesForm: TRecipesForm;

implementation

uses
  modern_design_theme;

{$R *.lfm}

resourcestring
  rsRecipes = 'Recipes';
  rsShopping = 'Shopping list';
  rsAllRecipes = 'All recipes';
  rsQuick = '20 minutes or less';
  rsBreakfast = 'Breakfast';
  rsRecipeCount = '%d recipes';
  rsOneRecipe = '1 recipe';
  rsNoRecipes = 'No recipes match your search';
  rsMinutes = '%d min';
  rsServings = '%d min · %d servings';
  rsPrep = 'Prepare';
  rsMake = 'Make';
  rsServe = 'Serve';
  rsStep = 'Step %d of %d';
  rsAdded = 'Ingredients added to your shopping list';
  rsShoppingCounts = '%d items · %d remaining';
  rsOneItem = '1 item · %d remaining';
  rsAccentDefault = 'Default';
  rsAccentSage = 'Sage';
  rsAccentBlue = 'Blue';
  rsAccentPlum = 'Plum';
  rsUseLight = 'Switch to light mode';
  rsUseDark = 'Switch to dark mode';

const
  BaseServings = 2;
  LightAccents: array[0..3] of string = ('', '#36694E', '#2E6795', '#79508B');
  DarkAccents: array[0..3] of string = ('', '#9DD2A9', '#96C8F0', '#D9ACEB');

function FindPhotoAtlas: string;
var
  Folder: string;
  Level: Integer;
begin
  Folder := ExtractFilePath(ExpandFileName(ParamStr(0)));
  for Level := 1 to 8 do
  begin
    Result := Folder + 'assets' + PathDelim + 'recipe-photos.png';
    if FileExists(Result) then Exit;
    Folder := ExtractFilePath(ExcludeTrailingPathDelimiter(Folder));
    if Folder = '' then Break;
  end;
  Result := '';
end;

procedure TRecipesForm.LoadRecipePhotos;
var
  Path: string;
  Atlas, Crop: TBGRABitmap;
  Stream: TMemoryStream;
  Id: TRecipeId;
  CellWidth, CellHeight, X, Y, PaddingY: Integer;
begin
  Path := FindPhotoAtlas;
  if Path = '' then Exit;
  Atlas := TBGRABitmap.Create(Path);
  try
    CellWidth := Atlas.Width div 3;
    CellHeight := Atlas.Height div 2;
    PaddingY := CellHeight div 6;
    for Id := Low(TRecipeId) to High(TRecipeId) do
    begin
      X := (Ord(Id) mod 3) * CellWidth;
      Y := (Ord(Id) div 3) * CellHeight;
      Crop := Atlas.GetPart(Rect(X + 1, Y + PaddingY, X + CellWidth - 1,
        Y + CellHeight - PaddingY)) as TBGRABitmap;
      try
        Stream := TMemoryStream.Create;
        try
          Crop.SaveToStreamAsPng(Stream);
          Stream.Position := 0;
          FPhotos[Id] := TPicture.Create;
          FPhotos[Id].LoadFromStream(Stream);
        finally
          Stream.Free;
        end;
      finally
        Crop.Free;
      end;
    end;
  finally
    Atlas.Free;
  end;
end;

procedure TRecipesForm.FormCreate(Sender: TObject);
var
  Id: TRecipeId;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(Controller);
  FCards[0] := Card0; FCards[1] := Card1; FCards[2] := Card2;
  FCards[3] := Card3; FCards[4] := Card4; FCards[5] := Card5;
  FCovers[0] := Cover0; FCovers[1] := Cover1; FCovers[2] := Cover2;
  FCovers[3] := Cover3; FCovers[4] := Cover4; FCovers[5] := Cover5;
  FOpen[0] := Open0; FOpen[1] := Open1; FOpen[2] := Open2;
  FOpen[3] := Open3; FOpen[4] := Open4; FOpen[5] := Open5;
  FMeta[0] := Meta0; FMeta[1] := Meta1; FMeta[2] := Meta2;
  FMeta[3] := Meta3; FMeta[4] := Meta4; FMeta[5] := Meta5;
  for Id := Low(TRecipeId) to High(TRecipeId) do
  begin
    FRecipes[Id] := Recipe(Id);
    FServings[Id] := BaseServings;
  end;
  LoadRecipePhotos;
  CategoryPicker.Items.Add(rsAllRecipes);
  CategoryPicker.Items.Add(rsQuick);
  CategoryPicker.Items.Add(rsBreakfast);
  CategoryPicker.ItemIndex := 0;
  ViewNav.Items.Add(rsRecipes);
  ViewNav.Items.Add(rsShopping);
  ViewNav.ItemIndex := 0;
  Steps.Items.Add(rsPrep);
  Steps.Items.Add(rsMake);
  Steps.Items.Add(rsServe);
  AccentPicker.Items.Add(rsAccentDefault);
  AccentPicker.Items.Add(rsAccentSage);
  AccentPicker.Items.Add(rsAccentBlue);
  AccentPicker.Items.Add(rsAccentPlum);
  AccentPicker.ItemIndex := 0;
  LibraryPage.TabVisible := False;
  DetailPage.TabVisible := False;
  ShoppingPage.TabVisible := False;
  Pages.ActivePage := LibraryPage;
  FReady := True;
  UpdateModeButton;
  UpdateShelf;
  ActiveControl := ViewNav;
end;

procedure TRecipesForm.FormDestroy(Sender: TObject);
var
  Id: TRecipeId;
begin
  for Id := Low(TRecipeId) to High(TRecipeId) do FPhotos[Id].Free;
end;

procedure TRecipesForm.UpdateModeButton;
begin
  if Controller.Mode = 'light' then
  begin
    ModeButton.GlyphName := 'moon';
    ModeButton.Hint := rsUseDark;
  end
  else
  begin
    ModeButton.GlyphName := 'sun';
    ModeButton.Hint := rsUseLight;
  end;
  ModeButton.AccessibleName := ModeButton.Hint;
end;

procedure TRecipesForm.ModeClick(Sender: TObject);
begin
  if Controller.Mode = 'light' then Controller.Mode := 'dark'
  else Controller.Mode := 'light';
  AccentChange(AccentPicker);
  UpdateModeButton;
end;

procedure TRecipesForm.AccentChange(Sender: TObject);
var
  Selection: Integer;
begin
  if not FReady then Exit;
  Selection := AccentPicker.ItemIndex;
  if (Selection <= 0) or (Selection > High(LightAccents)) then Controller.ResetAccent
  else if Controller.Mode = 'light' then Controller.SetAccent(LightAccents[Selection])
  else Controller.SetAccent(DarkAccents[Selection]);
  ApplyChromeTheme(Controller);
end;

procedure TRecipesForm.ViewChange(Sender: TObject);
begin
  if not FReady then Exit;
  if ViewNav.ItemIndex = 1 then
  begin
    RefreshShopping;
    Pages.ActivePage := ShoppingPage;
  end
  else
  begin
    UpdateShelf;
    Pages.ActivePage := LibraryPage;
  end;
end;

procedure TRecipesForm.FilterChange(Sender: TObject);
begin
  if FReady then UpdateShelf;
end;

procedure TRecipesForm.UpdateShelf;
var
  Id: TRecipeId;
  Slot: Integer;
  Query: string;
begin
  Query := UTF8LowerCase(Trim(SearchEdit.Text));
  Slot := 0;
  for Id := Low(TRecipeId) to High(TRecipeId) do
  begin
    if (CategoryPicker.ItemIndex = 1) and (FRecipes[Id].Minutes > 20) then Continue;
    if (CategoryPicker.ItemIndex = 2) and not FRecipes[Id].Breakfast then Continue;
    if (Query <> '') and (Pos(Query, UTF8LowerCase(FRecipes[Id].Title + ' ' + FRecipes[Id].Summary)) = 0) then Continue;
    FCards[Slot].Visible := True;
    FCovers[Slot].Tag := Ord(Id);
    FCovers[Slot].Hint := FRecipes[Id].Title;
    if FPhotos[Id] <> nil then FCovers[Slot].Picture.Assign(FPhotos[Id]);
    FOpen[Slot].Tag := Ord(Id);
    FOpen[Slot].Caption := FRecipes[Id].Title;
    FMeta[Slot].Caption := Format(rsServings, [FRecipes[Id].Minutes, FServings[Id]]);
    Inc(Slot);
  end;
  case Slot of
    0: RecipeCount.Caption := rsNoRecipes;
    1: RecipeCount.Caption := rsOneRecipe;
  else
    RecipeCount.Caption := Format(rsRecipeCount, [Slot]);
  end;
  for Slot := Slot to High(FCards) do FCards[Slot].Visible := False;
end;

procedure TRecipesForm.OpenClick(Sender: TObject);
begin
  ShowRecipe(TRecipeId(TControl(Sender).Tag));
end;

procedure TRecipesForm.BackClick(Sender: TObject);
begin
  ViewNav.ItemIndex := 0;
  ViewChange(ViewNav);
end;

procedure TRecipesForm.ShowRecipe(Id: TRecipeId);
begin
  FCurrent := Id;
  FUpdating := True;
  try
    DetailTitle.Caption := FRecipes[Id].Title;
    DetailTime.Caption := Format(rsMinutes, [FRecipes[Id].Minutes]);
    if FPhotos[Id] <> nil then DetailPhoto.Picture.Assign(FPhotos[Id]);
    RecipeIntro.Caption := FRecipes[Id].Summary;
    IngredientFeedback.Caption := '';
    ServingsEdit.Value := FServings[Id];
    Steps.StepIndex := 0;
  finally
    FUpdating := False;
  end;
  RefreshIngredients;
  StepChange(Steps);
  Pages.ActivePage := DetailPage;
  ActiveControl := BackButton;
end;

procedure TRecipesForm.RefreshIngredients;
var
  Item: TIngredient;
  Index: Integer;
begin
  FUpdating := True;
  IngredientsList.Items.BeginUpdate;
  try
    IngredientsList.Items.Clear;
    for Item in FRecipes[FCurrent].Ingredients do
    begin
      Index := IngredientsList.Items.Add(IngredientLine(Item.Food, Item.Quantity * FServings[FCurrent] / BaseServings));
      IngredientsList.Checked[Index] := FPrepared[FCurrent, Item.Food];
    end;
  finally
    IngredientsList.Items.EndUpdate;
    FUpdating := False;
  end;
end;

procedure TRecipesForm.ServingsChange(Sender: TObject);
var
  Quantity: Integer;
begin
  if not FReady or FUpdating then Exit;
  Quantity := EnsureRange(Round(ServingsEdit.Value), 1, 12);
  if Quantity = FServings[FCurrent] then Exit;
  FServings[FCurrent] := Quantity;
  IngredientFeedback.Caption := '';
  RefreshIngredients;
end;

procedure TRecipesForm.IngredientChecked(Sender: TObject);
var
  Index: Integer;
begin
  if FUpdating then Exit;
  for Index := 0 to High(FRecipes[FCurrent].Ingredients) do
    FPrepared[FCurrent, FRecipes[FCurrent].Ingredients[Index].Food] := IngredientsList.Checked[Index];
end;

procedure TRecipesForm.StepChange(Sender: TObject);
var
  Index: Integer;
begin
  if not FReady or FUpdating then Exit;
  Index := EnsureRange(Steps.StepIndex, 0, High(FRecipes[FCurrent].Method));
  StepHeading.Caption := Format(rsStep, [Index + 1, Length(FRecipes[FCurrent].Method)]);
  StepBody.Caption := FRecipes[FCurrent].Method[Index];
  PrevStep.Enabled := Index > 0;
  NextStep.Enabled := Index < High(FRecipes[FCurrent].Method);
end;

procedure TRecipesForm.StepMove(Sender: TObject);
begin
  if Sender = NextStep then Steps.StepIndex := Steps.StepIndex + 1
  else Steps.StepIndex := Steps.StepIndex - 1;
  StepChange(Steps);
end;

procedure TRecipesForm.AddIngredients(Sender: TObject);
var
  Item: TIngredient;
begin
  for Item in FRecipes[FCurrent].Ingredients do
  begin
    FShoppingAmounts[Item.Food] := FShoppingAmounts[Item.Food] + Item.Quantity * FServings[FCurrent] / BaseServings;
    FPurchased[Item.Food] := False;
  end;
  IngredientFeedback.Caption := rsAdded;
end;

procedure TRecipesForm.RefreshShopping;
var
  Food: TFood;
  Index: Integer;
begin
  FUpdating := True;
  ShoppingList.Items.BeginUpdate;
  try
    ShoppingList.Items.Clear;
    SetLength(FShoppingFoods, 0);
    for Food := Low(TFood) to High(TFood) do
      if FShoppingAmounts[Food] > 0 then
      begin
        Index := ShoppingList.Items.Add(IngredientLine(Food, FShoppingAmounts[Food]));
        SetLength(FShoppingFoods, Index + 1);
        FShoppingFoods[Index] := Food;
        ShoppingList.Checked[Index] := FPurchased[Food];
      end;
  finally
    ShoppingList.Items.EndUpdate;
    FUpdating := False;
  end;
  ShoppingList.Visible := Length(FShoppingFoods) > 0;
  EmptyShopping.Visible := not ShoppingList.Visible;
  UpdateShoppingStatus;
end;

procedure TRecipesForm.UpdateShoppingStatus;
var
  Food: TFood;
  Remaining: Integer;
begin
  Remaining := 0;
  for Food in FShoppingFoods do if not FPurchased[Food] then Inc(Remaining);
  if Length(FShoppingFoods) = 1 then ShoppingStatus.Caption := Format(rsOneItem, [Remaining])
  else ShoppingStatus.Caption := Format(rsShoppingCounts, [Length(FShoppingFoods), Remaining]);
  RemoveChecked.Enabled := Length(FShoppingFoods) > Remaining;
end;

procedure TRecipesForm.ShoppingChecked(Sender: TObject);
var
  Index: Integer;
begin
  if FUpdating then Exit;
  for Index := 0 to High(FShoppingFoods) do FPurchased[FShoppingFoods[Index]] := ShoppingList.Checked[Index];
  UpdateShoppingStatus;
end;

procedure TRecipesForm.RemovePurchased(Sender: TObject);
var
  Food: TFood;
begin
  for Food in FShoppingFoods do
    if FPurchased[Food] then
    begin
      FShoppingAmounts[Food] := 0;
      FPurchased[Food] := False;
    end;
  RefreshShopping;
end;

procedure TRecipesForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
