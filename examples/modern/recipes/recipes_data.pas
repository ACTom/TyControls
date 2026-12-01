
unit recipes_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TRecipeId = (rcLemon, rcToast, rcSalmon, rcRigatoni, rcOats, rcSoba);
  TFood = (fdChickpeas, fdFarro, fdCucumber, fdLemon, fdOliveOil, fdParsley,
    fdTomatoes, fdRicotta, fdBread, fdBasil, fdSalmon, fdMiso, fdRice, fdBroccolini,
    fdPasta, fdParmesan, fdBlueberries, fdYogurt, fdOats, fdMaple, fdSoba, fdCarrot,
    fdSesameOil, fdScallions);
  TIngredient = record
    Food: TFood;
    Quantity: Double;
  end;
  TRecipe = record
    Title, Summary: string;
    Minutes: Integer;
    Breakfast: Boolean;
    Ingredients: array of TIngredient;
    Method: array[0..2] of string;
  end;

function Recipe(Id: TRecipeId): TRecipe;
function FoodName(Food: TFood): string;
function FoodUnit(Food: TFood): string;
function IngredientLine(Food: TFood; Quantity: Double): string;

implementation

uses SysUtils;

resourcestring
  rsChickpeas = 'Chickpeas';
  rsFarro = 'Farro';
  rsCucumber = 'Cucumber';
  rsLemon = 'Lemon';
  rsOliveOil = 'Olive oil';
  rsParsley = 'Parsley';
  rsTomatoes = 'Cherry tomatoes';
  rsRicotta = 'Ricotta';
  rsBread = 'Sourdough';
  rsBasil = 'Basil';
  rsSalmon = 'Salmon fillet';
  rsMiso = 'White miso';
  rsRice = 'Cooked rice';
  rsBroccolini = 'Broccolini';
  rsPasta = 'Rigatoni';
  rsParmesan = 'Parmesan';
  rsBlueberries = 'Blueberries';
  rsYogurt = 'Plain yogurt';
  rsOats = 'Rolled oats';
  rsMaple = 'Maple syrup';
  rsSoba = 'Soba noodles';
  rsCarrot = 'Carrot';
  rsSesameOil = 'Sesame oil';
  rsScallions = 'Scallions';
  rsGrams = 'g';
  rsMilliliters = 'ml';
  rsWhole = 'whole';
  rsSlices = 'slices';
  rsIngredient = '%s   %s %s';

  rsLemonTitle = 'Lemon chickpea bowl';
  rsLemonAbout = 'Nutty farro, crisp cucumber and chickpeas with a bright lemon dressing.';
  rsLemonPrep = 'Cook the farro and drain the chickpeas. Dice the cucumber and chop the parsley.';
  rsLemonMake = 'Whisk lemon juice with olive oil. Toss the farro, vegetables and chickpeas in the dressing.';
  rsLemonServe = 'Spoon into bowls and finish with parsley, cracked pepper and lemon zest.';
  rsToastTitle = 'Ricotta tomato toast';
  rsToastAbout = 'Creamy ricotta and sweet cherry tomatoes on golden slices of sourdough.';
  rsToastPrep = 'Halve the tomatoes, tear the basil and toast the sourdough until crisp.';
  rsToastMake = 'Spread ricotta on the toast, then add the tomatoes and drizzle with olive oil.';
  rsToastServe = 'Scatter torn basil over the toast and serve while it is warm.';
  rsSalmonTitle = 'Miso salmon and rice';
  rsSalmonAbout = 'A savory glazed fillet with warm rice and roasted greens.';
  rsSalmonPrep = 'Pat the salmon dry. Whisk the miso with olive oil, then brush it over each fillet.';
  rsSalmonMake = 'Roast the salmon and broccolini until cooked through. Warm the rice.';
  rsSalmonServe = 'Divide the rice between plates and top with salmon and broccolini.';
  rsPastaTitle = 'Roasted tomato rigatoni';
  rsPastaAbout = 'Burst tomatoes, fragrant basil and shaved Parmesan tossed with rigatoni.';
  rsPastaPrep = 'Toss the tomatoes in olive oil and roast until they soften. Boil the pasta separately.';
  rsPastaMake = 'Fold the drained rigatoni into the tomatoes with a splash of pasta water.';
  rsPastaServe = 'Finish with basil and shaved Parmesan, and serve immediately.';
  rsOatsTitle = 'Blueberry oat bowl';
  rsOatsAbout = 'A quick breakfast with creamy yogurt, berries and maple syrup.';
  rsOatsPrep = 'Rinse the blueberries and measure the oats and yogurt.';
  rsOatsMake = 'Divide the yogurt between bowls and top with oats and blueberries.';
  rsOatsServe = 'Drizzle with maple syrup and serve chilled.';
  rsSobaTitle = 'Sesame soba noodles';
  rsSobaAbout = 'Cool buckwheat noodles with crisp vegetables and a fragrant sesame dressing.';
  rsSobaPrep = 'Cook the soba, rinse under cool water and drain. Slice the carrot and scallions.';
  rsSobaMake = 'Toss the noodles with sesame oil and the vegetables.';
  rsSobaServe = 'Top with scallions and serve the noodles cold or at room temperature.';

function Amount(Food: TFood; Quantity: Double): TIngredient;
begin
  Result.Food := Food;
  Result.Quantity := Quantity;
end;

function MakeRecipe(const Title, Summary, PrepareText, MakeText, ServeText: string;
  Minutes: Integer; Breakfast: Boolean; const Ingredients: array of TIngredient): TRecipe;
var
  Index: Integer;
begin
  Result.Title := Title;
  Result.Summary := Summary;
  Result.Minutes := Minutes;
  Result.Breakfast := Breakfast;
  Result.Method[0] := PrepareText;
  Result.Method[1] := MakeText;
  Result.Method[2] := ServeText;
  SetLength(Result.Ingredients, Length(Ingredients));
  for Index := 0 to High(Ingredients) do Result.Ingredients[Index] := Ingredients[Index];
end;

function Recipe(Id: TRecipeId): TRecipe;
begin
  case Id of
    rcLemon: Result := MakeRecipe(rsLemonTitle, rsLemonAbout, rsLemonPrep, rsLemonMake,
      rsLemonServe, 25, False, [Amount(fdChickpeas, 200), Amount(fdFarro, 120),
      Amount(fdCucumber, 100), Amount(fdLemon, 1), Amount(fdOliveOil, 20), Amount(fdParsley, 10)]);
    rcToast: Result := MakeRecipe(rsToastTitle, rsToastAbout, rsToastPrep, rsToastMake,
      rsToastServe, 15, True, [Amount(fdTomatoes, 150), Amount(fdRicotta, 120),
      Amount(fdBread, 4), Amount(fdBasil, 8), Amount(fdOliveOil, 10)]);
    rcSalmon: Result := MakeRecipe(rsSalmonTitle, rsSalmonAbout, rsSalmonPrep, rsSalmonMake,
      rsSalmonServe, 35, False, [Amount(fdSalmon, 320), Amount(fdMiso, 30),
      Amount(fdRice, 300), Amount(fdBroccolini, 150), Amount(fdOliveOil, 12)]);
    rcRigatoni: Result := MakeRecipe(rsPastaTitle, rsPastaAbout, rsPastaPrep, rsPastaMake,
      rsPastaServe, 30, False, [Amount(fdPasta, 200), Amount(fdTomatoes, 250),
      Amount(fdParmesan, 35), Amount(fdBasil, 10), Amount(fdOliveOil, 20)]);
    rcOats: Result := MakeRecipe(rsOatsTitle, rsOatsAbout, rsOatsPrep, rsOatsMake,
      rsOatsServe, 10, True, [Amount(fdBlueberries, 100), Amount(fdYogurt, 250),
      Amount(fdOats, 70), Amount(fdMaple, 15)]);
    rcSoba: Result := MakeRecipe(rsSobaTitle, rsSobaAbout, rsSobaPrep, rsSobaMake,
      rsSobaServe, 20, False, [Amount(fdSoba, 180), Amount(fdCarrot, 100),
      Amount(fdSesameOil, 18), Amount(fdScallions, 25)]);
  end;
end;

function FoodName(Food: TFood): string;
begin
  case Food of
    fdChickpeas: Result := rsChickpeas;
    fdFarro: Result := rsFarro;
    fdCucumber: Result := rsCucumber;
    fdLemon: Result := rsLemon;
    fdOliveOil: Result := rsOliveOil;
    fdParsley: Result := rsParsley;
    fdTomatoes: Result := rsTomatoes;
    fdRicotta: Result := rsRicotta;
    fdBread: Result := rsBread;
    fdBasil: Result := rsBasil;
    fdSalmon: Result := rsSalmon;
    fdMiso: Result := rsMiso;
    fdRice: Result := rsRice;
    fdBroccolini: Result := rsBroccolini;
    fdPasta: Result := rsPasta;
    fdParmesan: Result := rsParmesan;
    fdBlueberries: Result := rsBlueberries;
    fdYogurt: Result := rsYogurt;
    fdOats: Result := rsOats;
    fdMaple: Result := rsMaple;
    fdSoba: Result := rsSoba;
    fdCarrot: Result := rsCarrot;
    fdSesameOil: Result := rsSesameOil;
    fdScallions: Result := rsScallions;
  end;
end;

function FoodUnit(Food: TFood): string;
begin
  case Food of
    fdLemon: Result := rsWhole;
    fdBread: Result := rsSlices;
    fdOliveOil, fdSesameOil, fdMaple: Result := rsMilliliters;
  else
    Result := rsGrams;
  end;
end;

function IngredientLine(Food: TFood; Quantity: Double): string;
begin
  Result := Format(rsIngredient, [FoodName(Food), FormatFloat('0.##', Quantity), FoodUnit(Food)]);
end;

end.
