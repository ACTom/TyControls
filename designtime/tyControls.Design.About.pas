unit tyControls.Design.About;
{$mode objfpc}{$H+}
{ #333: the library's own About box -- what the '...' on every control's Version property opens
  in the Object Inspector (TTyVersionEditor, tyControls.Design.PropEditors).

  It says what TyControls is: the TyControls mark, the name and the version, who made it, the
  homepage and the issues page, the credits and the text of COPYING.modifiedLGPL. Before #333
  it passed no icon, and the dialog fell back to Application.Icon -- in the IDE, the IDE's own.

  Kept out of the property editors so that it needs nothing from the IDE: the test project
  builds this unit and checks what the box says (tests/test.design.about.pas).

  The mark is tycontrols_mark.lrs, the 256 px PNG that scripts/gen-appicon.ps1 renders with the
  examples' icons. Only this package includes it, so no application carries it. }
interface

uses
  Classes, SysUtils, Graphics, LResources,
  tyControls.Types, tyControls.Dialogs.About;

resourcestring
  rsDtAboutTitle   = 'About TyControls';
  rsDtAboutTagline = 'BGRABitmap-drawn, .tycss-themed LCL control library';
  rsDtAboutLicense = 'Modified LGPL';
  { The credits, a line each: short, so that a line rarely wraps. }
  rsDtAboutCreditBGRA    = 'BGRABitmap: Johann Elsass and contributors (modified LGPL)';
  rsDtAboutCreditLucide  = 'Lucide icons: Lucide Icons and contributors (ISC)';
  rsDtAboutCreditFeather = 'Feather icons, which some Lucide icons come from: Cole Bemis (MIT)';
  rsDtAboutCreditXterm   = 'xterm.js (the terminal view): the xterm.js authors (MIT)';
  rsDtAboutCreditUnicode = 'Unicode character data: Unicode, Inc. (Unicode License v3)';

{ Everything the box shows. AppIcon is the mark, owned by this unit and alive until the package
  is unloaded; the dialog copies it when it is built. No support address and no release notes:
  both would have to be edited by hand at every release. }
function TyDesignAboutInfo: TTyAboutInfo;
{ Shows the box, modal. }
procedure TyShowDesignAbout;

implementation

const
  Developer = 'ACTom';
  CopyrightLine = 'Copyright (c) 2025-2026 ACTom';
  { COPYING.modifiedLGPL.txt word for word, a paragraph to a line so that the dialog's text box
    wraps it; the address keeps its lines. test.design.about holds it to the file. }
  LicenseText =
    'This is the file COPYING.modifiedLGPL, it applies to all units of the TyControls ' +
    'library.' + LineEnding + LineEnding +
    'These files are distributed under the GNU Lesser General Public License, version 2.1 or ' +
    '(at your option) any later version (see the file COPYING.LGPL), with the following ' +
    'modification:' + LineEnding + LineEnding +
    'As a special exception, the copyright holders of this library give you permission to ' +
    'link this library with independent modules to produce an executable, regardless of the ' +
    'license terms of these independent modules, and to copy and distribute the resulting ' +
    'executable under terms of your choice, provided that you also meet, for each linked ' +
    'independent module, the terms and conditions of the license of that module. An ' +
    'independent module is a module which is not derived from or based on this library. If ' +
    'you modify this library, you may extend this exception to your version of the library, ' +
    'but you are not obligated to do so. If you do not wish to do so, delete this exception ' +
    'statement from your version.' + LineEnding + LineEnding +
    'If you didn''t receive a copy of the file COPYING.LGPL, contact:' + LineEnding +
    '      Free Software Foundation, Inc.,' + LineEnding +
    '      51 Franklin Street, Fifth Floor' + LineEnding +
    '      Boston, MA  02110-1301' + LineEnding +
    '      USA';

var
  FMark: TPortableNetworkGraphic = nil;

function Mark: TGraphic;
begin
  if FMark = nil then
  begin
    FMark := TPortableNetworkGraphic.Create;
    FMark.LoadFromLazarusResource('tycontrols_mark');
  end;
  Result := FMark;
end;

function TyDesignAboutInfo: TTyAboutInfo;
begin
  Result := Default(TTyAboutInfo);
  Result.AppName := 'TyControls';
  Result.Version := TyVersion;           // the dialog's pill says "Version" itself
  Result.Developer := Developer;
  Result.AppIcon := Mark;
  Result.Description := rsDtAboutTagline;
  Result.Copyright := CopyrightLine;
  Result.License := rsDtAboutLicense;
  Result.Homepage := TyHomepageUrl;
  Result.IssueURL := TyHomepageUrl + '/issues';
  Result.Credits := rsDtAboutCreditBGRA + LineEnding + rsDtAboutCreditLucide + LineEnding +
    rsDtAboutCreditFeather + LineEnding + rsDtAboutCreditXterm + LineEnding +
    rsDtAboutCreditUnicode;
  Result.LicenseText := LicenseText;
end;

procedure TyShowDesignAbout;
begin
  TyShowAbout(rsDtAboutTitle, TyDesignAboutInfo);
end;

initialization
  {$I tycontrols_mark.lrs}

finalization
  FreeAndNil(FMark);

end.
