unit test.design.about;
{$mode objfpc}{$H+}

{ #333: the About box the '...' on every control's Version property opens in the Object
  Inspector -- the library's own, so it says what TyControls is and who made it.

  It carries the TyControls mark (the blue "Ty" square of the examples), not whatever
  Application.Icon holds -- in the IDE that is the IDE's own icon. It names the library and
  its version, the developer and the copyright, links to the homepage and the issues page,
  opens the text of COPYING.modifiedLGPL under the license row and credits the third-party
  work the library ships or builds on. It has no support address and no release notes: both
  would have to be edited by hand at every release.

  The box itself lives in designtime/tyControls.Design.About, which needs nothing from the IDE
  and is built here; the property editor that opens it is not (it needs IDEIntf), so the last
  test reads its source. }

interface

uses
  Classes, SysUtils, Graphics, Forms, fpcunit, testregistry,
  tyControls.Types, tyControls.Image, tyControls.Dialogs.About, tyControls.Design.About,
  test.designregistry;

type
  TDesignAboutTest = class(TTestCase)
  published
    procedure TestCarriesTheLibrarysMark;
    procedure TestTheDialogShowsTheMarkAndNotTheApplicationsIcon;
    procedure TestNamesTheLibraryAndItsVersion;
    procedure TestSaysWhoMadeIt;
    procedure TestLinksToTheHomepageAndTheIssues;
    procedure TestTheLicenseOpensTheExceptionFile;
    procedure TestCreditsTheWorkItShipsAndBuildsOn;
    procedure TestTheVersionEditorOpensIt;
  end;

implementation

{ Runs of whitespace as one space, trimmed: the file wraps its lines at 78 columns, the box
  gives the memo whole paragraphs to wrap. }
function Collapse(const S: string): string;
var
  i: Integer;
  space: Boolean;
begin
  Result := '';
  space := False;
  for i := 1 to Length(S) do
    if S[i] in [' ', #9, #10, #13] then
      space := True
    else
    begin
      if space and (Result <> '') then Result := Result + ' ';
      space := False;
      Result := Result + S[i];
    end;
end;

function FileText(const APath: string): string;
var
  lines: TStringList;
begin
  lines := TStringList.Create;
  try
    lines.LoadFromFile(APath);
    Result := lines.Text;
  finally
    lines.Free;
  end;
end;

procedure TDesignAboutTest.TestCarriesTheLibrarysMark;
var
  info: TTyAboutInfo;
  bmp: TBitmap;
  c: TColor;
begin
  info := TyDesignAboutInfo;
  AssertNotNull('an icon', info.AppIcon);
  AssertFalse('the icon is not empty', info.AppIcon.Empty);
  AssertTrue('not the application''s icon', info.AppIcon <> TGraphic(Application.Icon));
  AssertEquals('square', info.AppIcon.Width, info.AppIcon.Height);
  AssertTrue(Format('large enough for 64 px at twice the PPI: %d', [info.AppIcon.Width]),
    info.AppIcon.Width >= 128);
  { The mark is a blue square with a white "Ty": near its lower right corner, inside the
    rounding, the square is the accent blue (#3B82F6 at the bottom). }
  bmp := TBitmap.Create;
  try
    bmp.SetSize(info.AppIcon.Width, info.AppIcon.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    bmp.Canvas.Draw(0, 0, info.AppIcon);
    c := ColorToRGB(bmp.Canvas.Pixels[bmp.Width * 9 div 10, bmp.Height * 9 div 10]);
    AssertTrue(Format('the square is blue: R %d G %d B %d',
      [Red(c), Green(c), Blue(c)]), (Blue(c) > 200) and (Red(c) < 120));
    c := ColorToRGB(bmp.Canvas.Pixels[bmp.Width * 22 div 64, bmp.Height * 17 div 64]);
    AssertTrue(Format('the T is white: R %d G %d B %d', [Red(c), Green(c), Blue(c)]),
      (Red(c) > 230) and (Green(c) > 230) and (Blue(c) > 230));
  finally
    bmp.Free;
  end;
end;

procedure TDesignAboutTest.TestTheDialogShowsTheMarkAndNotTheApplicationsIcon;
var
  info: TTyAboutInfo;
  d: TTyAboutForm;
  img: TTyImage;
  i: Integer;
begin
  info := TyDesignAboutInfo;
  d := TyBuildAboutDialog(rsDtAboutTitle, info);
  try
    img := nil;
    for i := 0 to d.ComponentCount - 1 do
      if d.Components[i] is TTyImage then img := TTyImage(d.Components[i]);
    AssertNotNull('the dialog has its image', img);
    AssertTrue('and shows it', img.Visible);
    AssertNotNull('a picture', img.Picture.Graphic);
    { Application.Icon is a TIcon; the mark is a PNG. }
    AssertEquals('the mark, not Application.Icon', info.AppIcon.ClassName,
      img.Picture.Graphic.ClassName);
    AssertEquals('at its own size', info.AppIcon.Width, img.Picture.Graphic.Width);
  finally
    d.Free;
  end;
end;

procedure TDesignAboutTest.TestNamesTheLibraryAndItsVersion;
var
  info: TTyAboutInfo;
begin
  info := TyDesignAboutInfo;
  AssertEquals('name', 'TyControls', info.AppName);
  { Bare: the dialog's pill says "Version 3.0.5" (or 版本 3.0.5) itself. }
  AssertEquals('the library''s version', TyVersion, info.Version);
  AssertEquals('the tagline', rsDtAboutTagline, info.Description);
  AssertEquals('no build', '', info.Build);
  AssertEquals('no release notes: they would be edited by hand every release', '',
    info.ReleaseNotes);
end;

procedure TDesignAboutTest.TestSaysWhoMadeIt;
var
  info: TTyAboutInfo;
begin
  info := TyDesignAboutInfo;
  AssertEquals('developer', 'ACTom', info.Developer);
  AssertTrue('copyright from 2025: ' + info.Copyright,
    Pos('Copyright (c) 2025', info.Copyright) = 1);
  AssertTrue('copyright holder: ' + info.Copyright,
    Copy(info.Copyright, Length(info.Copyright) - 4, 5) = 'ACTom');
end;

procedure TDesignAboutTest.TestLinksToTheHomepageAndTheIssues;
var
  info: TTyAboutInfo;
begin
  info := TyDesignAboutInfo;
  AssertEquals('homepage', TyHomepageUrl, info.Homepage);
  AssertEquals('issues', TyHomepageUrl + '/issues', info.IssueURL);
  AssertEquals('no support address', '', info.SupportURL);
end;

procedure TDesignAboutTest.TestTheLicenseOpensTheExceptionFile;
var
  info: TTyAboutInfo;
begin
  info := TyDesignAboutInfo;
  AssertEquals('the license name', rsDtAboutLicense, info.License);
  AssertEquals('the license name is the short one', 'Modified LGPL', info.License);
  AssertEquals('the text is COPYING.modifiedLGPL.txt, word for word',
    Collapse(FileText(RepoRoot + 'COPYING.modifiedLGPL.txt')), Collapse(info.LicenseText));
  AssertTrue('in paragraphs, not the file''s 78-column lines',
    Pos('library give you' + LineEnding, info.LicenseText) = 0);
end;

procedure TDesignAboutTest.TestCreditsTheWorkItShipsAndBuildsOn;
var
  info: TTyAboutInfo;
  lines: TStringList;
begin
  info := TyDesignAboutInfo;
  lines := TStringList.Create;
  try
    lines.Text := info.Credits;
    AssertTrue('one line each: ' + info.Credits, lines.Count >= 2);
    AssertTrue('BGRABitmap, which draws every control', Pos('BGRABitmap', info.Credits) > 0);
    AssertTrue('Lucide, whose icons the library ships', Pos('Lucide', info.Credits) > 0);
    AssertTrue('Feather, which some of those icons come from (MIT asks for the notice)',
      Pos('Feather', info.Credits) > 0);
    AssertTrue('xterm.js, which the terminal view is ported from', Pos('xterm.js', info.Credits) > 0);
    AssertTrue('the Unicode data behind the character widths', Pos('Unicode', info.Credits) > 0);
  finally
    lines.Free;
  end;
end;

procedure TDesignAboutTest.TestTheVersionEditorOpensIt;
var
  src: string;
begin
  src := FileText(RepoRoot + 'designtime' + PathDelim + 'tyControls.Design.PropEditors.pas');
  AssertTrue('the property editors open the design-time About box',
    Pos('TyShowDesignAbout', src) > 0);
  AssertEquals('and no longer build a short one of their own', 0, Pos('TyShowAbout(', src));
end;

initialization
  RegisterTest(TDesignAboutTest);
end.
