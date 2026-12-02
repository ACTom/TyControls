unit modern_design_theme;

{$mode objfpc}{$H+}

interface

uses
  Classes, tyControls.Controller;

procedure UseRuntimeTheme(ARoot: TComponent; var APreview: TTyStyleController);

implementation

uses
  SysUtils, TypInfo, tyControls.Form;

procedure UseRuntimeTheme(ARoot: TComponent; var APreview: TTyStyleController);
var
  I: Integer;

  procedure RestoreController(AComponent: TComponent; AController: TTyCustomStyleController);
  var
    ControllerProperty: PPropInfo;
  begin
    ControllerProperty := GetPropInfo(AComponent, 'Controller', [tkClass]);
    if (ControllerProperty <> nil) and
      (GetObjectProp(AComponent, ControllerProperty) = APreview) then
      SetObjectProp(AComponent, ControllerProperty, AController);
  end;

begin
  if (APreview = nil) or (csDesigning in ARoot.ComponentState) then Exit;

  // Run after LFM streaming and before OnCreate. Reset the bindings through
  // their setters so the controls register for the runtime theme's changes.
  for I := 0 to ARoot.ComponentCount - 1 do
    RestoreController(ARoot.Components[I], nil);
  if ARoot is TTyForm then
    RestoreController(ARoot, TyDefaultController)
  else
    RestoreController(ARoot, nil);
  FreeAndNil(APreview);
end;

end.
