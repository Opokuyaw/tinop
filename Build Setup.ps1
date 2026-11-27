# Builds Tinop's setup file - dist\TinopSetup-<version>.exe - to share with other people.
# Before building it checks every file for mistakes and runs the self-test, so a broken Tinop is never packaged.
# Needs Inno Setup (installed for your user). The version comes from $TinopVersion in Tinop.ps1:
# raise it there first when you publish a new version, so people's "newer Tinop?" check notices it.
# -SkipTests builds without running the self-test (quicker, for trying things out only).
param([switch]$SkipTests)
$ErrorActionPreference = 'Stop'
$src = $PSScriptRoot
$dist = Join-Path $src 'dist'

$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe", "$env:ProgramFiles\Inno Setup 7\ISCC.exe",
          "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { Write-Host 'Inno Setup is not installed. Get it from https://jrsoftware.org/isdl.php, then run this again.' -ForegroundColor Red; return }

$text = Get-Content -Raw (Join-Path $src 'Tinop.ps1')
if ($text -notmatch "(?m)^\`$TinopVersion\s*=\s*'(\d+\.\d+\.\d+)'") { Write-Host 'Could not find $TinopVersion in Tinop.ps1.' -ForegroundColor Red; return }
$version = $Matches[1]
$repo = $(if ($text -match "(?m)^\`$UpdateRepo\s*=\s*'([^']*)'") { $Matches[1] } else { '' })
Write-Host "Building Tinop $version" -ForegroundColor Cyan

# 1. every file reads as valid PowerShell
$broken = foreach ($f in @(Get-ChildItem $src -Filter '*.ps1') + @(Get-ChildItem (Join-Path $src 'lib') -Filter '*.ps1') + @(Get-ChildItem (Join-Path $src 'installer') -Filter '*.ps1')) {
    $errs = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$errs)
    if ($errs) { '{0} (line {1}): {2}' -f $f.Name, $errs[0].Extent.StartLineNumber, $errs[0].Message }
}
if ($broken) { Write-Host 'Not built - these files have mistakes:' -ForegroundColor Red; $broken | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }; return }

# 2. the self-test
if (-not $SkipTests) {
    Write-Host 'Running the self-test (about half a minute)...'
    $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $src 'Tinop.ps1') -SmokeTest 2>&1 | Out-String
    if ($out -notmatch 'SMOKE OK') { Write-Host 'Not built - the self-test failed:' -ForegroundColor Red; Write-Host $out; return }
    Write-Host 'Self-test passed.'
}

# 3. the icon, then the setup file
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$ico = Join-Path $dist 'Tinop.ico'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $src 'Tinop.ps1') -ExportIcon $ico
& $iscc /Q "/DAppVersion=$version" "/DSourceDir=$src" "/DOutputDir=$dist" "/DIconFile=$ico" (Join-Path $src 'installer\Tinop.iss')
if ($LASTEXITCODE -ne 0) { Write-Host "Not built - Inno Setup reported an error (code $LASTEXITCODE)." -ForegroundColor Red; return }
$setup = Join-Path $dist "TinopSetup-$version.exe"

Write-Host ''
Write-Host "Built: $setup" -ForegroundColor Green
Write-Host ('  {0:N0} KB   SHA256 {1}' -f ((Get-Item $setup).Length / 1KB), (Get-FileHash $setup -Algorithm SHA256).Hash)
if ((Get-Command git -ErrorAction SilentlyContinue) -and (& git -C $src status --porcelain 2>$null)) {
    Write-Host '  Note: this folder has changes that are not committed yet.' -ForegroundColor Yellow
}
Write-Host ''
if ($repo) {
    Write-Host "To publish it: on https://github.com/$repo/releases/new make a release with the tag v$version,"
    Write-Host "attach $(Split-Path $setup -Leaf), and publish. Tinop installs that check for updates will see it within a day."
} else {
    Write-Host 'The update check is off in this build ($UpdateRepo in Tinop.ps1 is empty).'
}
