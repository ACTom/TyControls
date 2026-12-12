<#
  Build a TyControls release bundle for a GitHub release.

  Ships ONLY what a consumer needs to use the library — the runtime + design-time
  source, the Lazarus packages, themes, i18n catalogs, user docs and examples — laid out exactly
  as in the repo so `tycontrols.lpk` / `tycontrols_db.lpk` / `tycontrols_print.lpk` /
  `tycontrols_dt.lpk` install unchanged.

  EXCLUDED: tests, tools/ (icon generator, gallery capture), scripts/, docs/superpowers
  (specs/plans), docs/gallery* (the screenshot pages),
  designtime/icons (PNG regeneration source — the packed .lrs is shipped instead),
  the auto-generated package units, and every build artifact (lib/, *.ppu/.o/.exe, ...).

  Output: dist/TyControls-<version>.zip  (dist/ is git-ignored).
  Usage:  pwsh -File scripts/make-release.ps1
          pwsh -File scripts/make-release.ps1 -Opm     # a final release: also the OPM package

  -Opm, for a final release only (a version with a pre-release label is refused), also
    * writes dist/opm/<version>/TyControls.zip + TyControls.json -- the package the Lazarus
      Online Package Manager maintainers add to the central repository (mail both to
      opm@lazarus-ide.org, or submit them from OPM). The zip holds the same files as the
      release bundle under a TyControls/ root (the JSON's PackageBaseDir); the JSON is what
      OPM's "Create repository package" writes, with the zip's size, MD5 and date filled in;
    * points update_TyControls.json (repo root) at this release: OPM reads it from main to
      offer the update, and downloads DownloadZipURL -- the GitHub release asset, whose
      TyControls-<version>/ root OPM copies into TyControls/ itself (opkman_zipper). Commit
      it to main only once the release asset is published, or OPM offers a dead link.
#>
param(
  [switch]$Opm
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent

# --- version (from the single source of truth) -----------------------------
$typesPath = Join-Path $root 'source/tyControls.Types.pas'
$m = [regex]::Match((Get-Content $typesPath -Raw), "TyVersion\s*=\s*'([^']+)'")
if (-not $m.Success) { throw "could not read TyVersion from $typesPath" }
$version = $m.Groups[1].Value
Write-Host "== TyControls release v$version =="
if ($Opm -and ($version -match '-')) { throw "-Opm is for a final release; v$version is a pre-release" }

# --- staging ---------------------------------------------------------------
$distDir = Join-Path $root 'dist'
$stage   = Join-Path $distDir "TyControls-$version"
$zip     = Join-Path $distDir "TyControls-$version.zip"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
if (Test-Path $zip)   { Remove-Item $zip -Force }
New-Item -ItemType Directory -Force $stage | Out-Null

# build artifacts / dev dirs to skip wherever they appear in a copied tree
$skip = '(^|[\\/])(lib|backup|\.git)([\\/]|$)'

function Add-Tree {
  param([string]$SrcRel, [string[]]$Exts, [string]$SkipRegex = '')
  $srcDir = Join-Path $root $SrcRel
  if (-not (Test-Path $srcDir)) { return }
  $base = (Resolve-Path $srcDir).Path
  Get-ChildItem -Path $srcDir -Recurse -File | ForEach-Object {
    if ($Exts -and ($_.Extension.ToLower() -notin $Exts)) { return }
    $rel = $_.FullName.Substring($base.Length).TrimStart('\', '/')
    if ($rel -match $skip) { return }
    if ($SkipRegex -and ($rel -match $SkipRegex)) { return }
    $dst = Join-Path $stage (Join-Path $SrcRel $rel)
    New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $dst
  }
}

# Compress-Archive stores entry names with '\' (Microsoft.PowerShell.Archive, still in 1.2.6):
# Windows unzippers read that as a separator, but unzip and OPM on Linux/macOS take it as part of
# the file name and extract a flat "TyControls\CHANGELOG.md". The zip spec says '/', so the
# entries are written by hand. $Dir's own name is the archive's root folder, as with
# Compress-Archive -Path $Dir.
function New-Zip {
  param([string]$Dir, [string]$Zip)
  Add-Type -AssemblyName System.IO.Compression
  $base = Split-Path $Dir -Parent
  $fs = [IO.File]::Open($Zip, [IO.FileMode]::CreateNew)
  try {
    $archive = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
    try {
      Get-ChildItem -LiteralPath $Dir -Recurse -File | Sort-Object FullName | ForEach-Object {
        $name = $_.FullName.Substring($base.Length).TrimStart('\', '/').Replace('\', '/')
        $entry = $archive.CreateEntry($name, [IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = $_.LastWriteTime
        $out = $entry.Open()
        try {
          $in = [IO.File]::OpenRead($_.FullName)
          try { $in.CopyTo($out) } finally { $in.Dispose() }
        } finally { $out.Dispose() }
      }
    } finally { $archive.Dispose() }
  } finally { $fs.Dispose() }
}

function Add-File {
  param([string]$Rel)
  $src = Join-Path $root $Rel
  if (-not (Test-Path $src)) { Write-Host "  (skip, not found: $Rel)"; return }
  $dst = Join-Path $stage $Rel
  New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
  Copy-Item -LiteralPath $src -Destination $dst
}

Write-Host '-- root + packages'
# THIRD-PARTY-NOTICES.md is not optional: the release ships source/tyControls.Icons.Lucide.pas,
# which embeds the ISC/MIT-licensed Lucide font bytes, and that file IS how the obligation is
# discharged (assets/lucide/ deliberately does not ship — nothing at run time reads it, and its
# only consumers are the test suite and the generator, neither of which is in the archive).
'README.md', 'README.en.md', 'CHANGELOG.md', 'CHANGELOG.en.md',
'COPYING.LGPL.txt', 'COPYING.modifiedLGPL.txt', 'THIRD-PARTY-NOTICES.md',
'tycontrols.lpk', 'tycontrols_db.lpk', 'tycontrols_print.lpk', 'tycontrols_dt.lpk' | ForEach-Object { Add-File $_ }

# source/ and designtime/ ship WHOLE. Both used to be filtered -- source/ by extension, and
# designtime/ by two hardcoded file names -- and both filters were silent: a package .lfm, .lrs
# or .res under source/, or a second design-time unit, would simply not be in the tarball, and
# the developer could never see it because the .lpk search path finds the file on disk. The
# user finds out when Lazarus fails to compile a unit the .lpk lists.
Write-Host '-- runtime source (whole tree)'
Add-Tree 'source' @()

Write-Host '-- design-time (whole tree except the PNG regeneration source)'
Add-Tree 'designtime' @() '(^|[\\/])icons([\\/]|$)'

Write-Host '-- themes (+ image assets referenced via url(), e.g. green''s photo)'
Add-Tree 'themes' @('.tycss', '.jpg', '.jpeg', '.png', '.webp', '.bmp', '.gif', '.svg')

Write-Host '-- languages (i18n .po/.pot catalogs; .lpk EnableI18N points here)'
Add-Tree 'languages' @('.po', '.pot')

Write-Host '-- docs (excluding docs/superpowers and the gallery -- screenshots for the web pages)'
Add-Tree 'docs' @('.md', '.png', '.svg', '.gif') '(^|[\\/])(superpowers([\\/]|$)|gallery)'

Write-Host '-- examples (source only)'
# The image extensions are the same set the themes rule above uses, and they are here for the
# same reason: examples/classic/theming keeps its OWN copy of a skin plus the photo that skin's url()
# points at, so without them that example shipped with a dead background-image. '.rtf': the
# documents examples/classic/richedit opens from its Samples menu.
Add-Tree 'examples' @('.pas', '.lpr', '.lpi', '.lfm', '.ico', '.tycss', '.inc', '.po', '.pot',
                      '.jpg', '.jpeg', '.png', '.webp', '.bmp', '.gif', '.svg', '.rtf')

# --- zip -------------------------------------------------------------------
Write-Host '-- zipping'
New-Zip $stage $zip

# --- OPM (final releases) ----------------------------------------------------
if ($Opm) {
  Write-Host '-- OPM package + update_TyControls.json'
  $opmDir = Join-Path $distDir "opm\$version"
  if (Test-Path $opmDir) { Remove-Item $opmDir -Recurse -Force }
  New-Item -ItemType Directory -Force $opmDir | Out-Null
  $pkgRoot = Join-Path $opmDir 'TyControls'
  Copy-Item $stage $pkgRoot -Recurse
  $opmZip = Join-Path $opmDir 'TyControls.zip'
  New-Zip $pkgRoot $opmZip
  Remove-Item $pkgRoot -Recurse -Force
  $lpkVersion = "$version.0"   # the .lpk's Major.Minor.Release.Build
  # RepositoryDate is a TDateTime: days since 1899-12-30, which is what ToOADate counts
  $json = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'opm\TyControls.json.template'), [Text.Encoding]::UTF8)
  $json = $json.Replace('@SIZE@', [string](Get-Item $opmZip).Length)
  $json = $json.Replace('@MD5@', (Get-FileHash $opmZip -Algorithm MD5).Hash.ToLower())
  $json = $json.Replace('@DATE@', [DateTime]::Now.ToOADate().ToString('R', [Globalization.CultureInfo]::InvariantCulture))
  $json = $json.Replace('@VERSION@', $lpkVersion)
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  [IO.File]::WriteAllText((Join-Path $opmDir 'TyControls.json'), $json, $utf8)
  # Rewritten whole from the template's package list, not patched in place: a package added
  # since the last release (tycontrols_db in 4.0) is offered as an update the moment the release
  # that contains it is out -- and not before, since OPM reads this file from main and an entry
  # ahead of its release would point at a zip that does not have the package.
  $upd = Join-Path $root 'update_TyControls.json'
  $names = @([regex]::Matches($json, '"Name"\s*:\s*"([^"]+\.lpk)"') | ForEach-Object { $_.Groups[1].Value })
  if ($names.Count -eq 0) { throw 'the OPM template names no package' }
  $entries = $names | ForEach-Object {
    "    {`n      `"ForceNotify`" : false,`n      `"InternalVersion`" : 1,`n      `"Name`" : `"$_`",`n      `"Version`" : `"$lpkVersion`"`n    }"
  }
  $text = "{`n  `"UpdateLazPackages`" : [`n" + ($entries -join ",`n") + "`n  ],`n" +
    "  `"UpdatePackageData`" : {`n    `"DisableInOPM`" : false,`n" +
    "    `"DownloadZipURL`" : `"https://github.com/ACTom/TyControls/releases/download/v$version/TyControls-$version.zip`",`n" +
    "    `"Name`" : `"TyControls`"`n  }`n}"
  [IO.File]::WriteAllText($upd, $text, $utf8)
  Write-Host "Wrote $opmZip + TyControls.json; update_TyControls.json now points at v$version" -ForegroundColor Green
}

Remove-Item $stage -Recurse -Force    # keep dist/ tidy: just the .zip

$fileCount = (Get-ChildItem -Path $zip).Length
$sizeKB = [math]::Round((Get-Item $zip).Length / 1KB, 1)
Write-Host ""
Write-Host "Wrote $zip  ($sizeKB KB)" -ForegroundColor Green
Write-Host "Upload this to the GitHub release for v$version."
