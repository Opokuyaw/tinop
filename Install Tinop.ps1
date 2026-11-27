# Installs Tinop for you (no admin needed), like a normal program:
#   - copies the app to its own home, %LOCALAPPDATA%\Programs\Tinop, so this folder is just your working copy
#     (edit it, move it, keep its git history - the installed Tinop isn't affected until you install again)
#   - adds Tinop to Settings > Apps, with an Uninstall button
#   - makes the Start menu and Desktop shortcuts, and starts it with Windows if it did before (or on a first install)
# Your settings and stats stay where they always are, in %APPDATA%\Tinop.
# Run it again any time to update the installed copy with the changes in this folder.
$ErrorActionPreference = 'Stop'
$src  = $PSScriptRoot
$dest = Join-Path $env:LOCALAPPDATA 'Programs\Tinop'
$appFiles = @('Tinop.ps1', 'Tinop.vbs', 'Uninstall Tinop.ps1', 'Uninstall Tinop.cmd')

# 1. Check this copy is complete and every file reads as valid PowerShell, before touching the installed one.
$missing = @($appFiles | Where-Object { -not (Test-Path (Join-Path $src $_)) })
if (-not (Test-Path (Join-Path $src 'lib\Tray.ps1'))) { $missing += 'lib folder' }
if ($missing) {
    Write-Host "Can't install: missing from ${src}: $($missing -join ', ')." -ForegroundColor Red
    Write-Host 'Copy the whole Tinop folder (with lib inside), then run Install Tinop.cmd again.' -ForegroundColor Red
    return
}
$broken = foreach ($f in @(Get-ChildItem -Path $src -Filter '*.ps1') + @(Get-ChildItem -Path (Join-Path $src 'lib') -Filter '*.ps1')) {
    $errs = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$errs)
    if ($errs) { '{0} (line {1}): {2}' -f $f.Name, $errs[0].Extent.StartLineNumber, $errs[0].Message }
}
if ($broken) {
    Write-Host "Can't install: these files have mistakes, so the installed Tinop was left as it is:" -ForegroundColor Red
    $broken | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    return
}

# 2. Stop any running copy (installed, this folder, or the old StandUp Buddy) so files can be replaced.
#    (Matches the app's own file name exactly - "\Tinop.ps1" - so this installer never stops itself.)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.ProcessId -ne $PID -and ($_.CommandLine -match '\\Tinop\.ps1' -or $_.CommandLine -match '\\StandUpBuddy\.ps1') } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 800

# 3. Copy the app. The old lib folder is replaced whole, so files removed here don't linger there.
if ($src.TrimEnd('\') -ieq $dest.TrimEnd('\')) { Write-Host 'Run Install Tinop.cmd from your Tinop working folder (e.g. D:\Tinop), not from the installed copy.' -ForegroundColor Red; return }
New-Item -ItemType Directory -Force -Path $dest | Out-Null
if (Test-Path (Join-Path $dest 'lib')) { Remove-Item (Join-Path $dest 'lib') -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $dest 'lib') | Out-Null
foreach ($f in $appFiles) { Copy-Item -LiteralPath (Join-Path $src $f) -Destination $dest -Force }
Copy-Item -Path (Join-Path $src 'lib\*.ps1') -Destination (Join-Path $dest 'lib') -Force
# Tinop's own copy of its brand font (Poppins) and its licence
if (Test-Path (Join-Path $dest 'fonts')) { Remove-Item (Join-Path $dest 'fonts') -Recurse -Force }
if (Test-Path (Join-Path $src 'fonts')) { Copy-Item -Path (Join-Path $src 'fonts') -Destination $dest -Recurse -Force }
$ico = Join-Path $dest 'Tinop.ico'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dest 'Tinop.ps1') -ExportIcon $ico

# which version this is: $TinopVersion from Tinop.ps1, plus the git commit when this folder has history
$version = '0.0.0'
if ((Get-Content -Raw (Join-Path $src 'Tinop.ps1')) -match "(?m)^\`$TinopVersion\s*=\s*'([\d.]+)'") { $version = $Matches[1] }
$commit = ''
if (Get-Command git -ErrorAction SilentlyContinue) {
    try {
        $commit = (& git -C $src rev-parse --short HEAD 2>$null)
        if ($commit -and (& git -C $src status --porcelain 2>$null)) { $commit += ' + changes not committed yet' }
    } catch { $commit = '' }
}
Set-Content -Path (Join-Path $dest 'version.txt') -Encoding UTF8 -Value @(
    "Tinop $version", $(if ($commit) { "from commit $commit" } else { 'from a folder without git history' }), "installed from $src on $(Get-Date -Format 'yyyy-MM-dd HH:mm')")

# 4. Shortcuts. Start with Windows if it did before, or on a first install (Tinop's own default).
$sh = New-Object -ComObject WScript.Shell
$programs = [Environment]::GetFolderPath('Programs')
$desktop  = [Environment]::GetFolderPath('Desktop')
$startDir = [Environment]::GetFolderPath('Startup')
$firstInstall = -not (Test-Path (Join-Path $programs 'Tinop.lnk'))
$hadStartup = (Test-Path (Join-Path $startDir 'StandUp Buddy.lnk')) -or (Test-Path (Join-Path $startDir 'Tinop.lnk'))
foreach ($folder in @($programs, $desktop, $startDir)) {   # shortcuts from when the app was called StandUp Buddy
    $old = Join-Path $folder 'StandUp Buddy.lnk'
    if (Test-Path $old) { Remove-Item $old -Force }
}
$vbs = Join-Path $dest 'Tinop.vbs'
$folders = @($programs, $desktop)
if ($hadStartup -or $firstInstall) { $folders += $startDir }
foreach ($folder in $folders) {
    $l = $sh.CreateShortcut((Join-Path $folder 'Tinop.lnk'))
    $l.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
    $l.Arguments = '"' + $vbs + '"'
    $l.WorkingDirectory = $dest
    if (Test-Path $ico) { $l.IconLocation = $ico + ',0' }
    $l.Description = 'Tinop - stand-up reminders'
    $l.Save()
}

# 5. Settings > Apps: an entry for you only (HKCU, so no admin), with an Uninstall button.
#    (If Tinop was installed before from TinopSetup.exe, that entry goes, so Tinop is only listed once.)
Remove-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Tinop_is1' -Recurse -Force -ErrorAction SilentlyContinue
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Tinop'
New-Item -Path $key -Force | Out-Null
$sizeKb = [int]((Get-ChildItem -Path $dest -Recurse -File | Measure-Object Length -Sum).Sum / 1KB)
$uninstall = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f (Join-Path $dest 'Uninstall Tinop.ps1')
$values = [ordered]@{
    DisplayName = 'Tinop'; DisplayVersion = $version; Publisher = 'Tinop'; Comments = 'Reminds you to stand up and move'
    DisplayIcon = "$ico,0"; InstallLocation = $dest; InstallDate = (Get-Date).ToString('yyyyMMdd')
    UninstallString = $uninstall; QuietUninstallString = $uninstall + ' -Quiet'
}
foreach ($n in $values.Keys) { New-ItemProperty -Path $key -Name $n -Value $values[$n] -PropertyType String -Force | Out-Null }
foreach ($n in 'NoModify', 'NoRepair') { New-ItemProperty -Path $key -Name $n -Value 1 -PropertyType DWord -Force | Out-Null }
New-ItemProperty -Path $key -Name 'EstimatedSize' -Value $sizeKb -PropertyType DWord -Force | Out-Null

# 6. Tidy away folders Tinop itself made before the rename.
$oldRoot = Join-Path (Split-Path $src -Parent) 'StandUp Buddy'
foreach ($old in @((Join-Path $env:LOCALAPPDATA 'StandUpBuddy'), (Join-Path $oldRoot 'StandUpBuddy'), (Join-Path $oldRoot 'Tinop'))) {
    if ((Test-Path $old) -and ($old -ne $src)) { Remove-Item $old -Recurse -Force -ErrorAction SilentlyContinue }
}
if ((Test-Path $oldRoot) -and -not (Get-ChildItem -LiteralPath $oldRoot -Force -ErrorAction SilentlyContinue)) {
    Remove-Item -LiteralPath $oldRoot -Force -ErrorAction SilentlyContinue
}

# 7. Start the installed copy.
Start-Process -FilePath (Join-Path $env:WINDIR 'System32\wscript.exe') -ArgumentList ('"' + $vbs + '"')
Write-Host ''
Write-Host "Tinop $version is installed and running from:"
Write-Host "  $dest"
if ($commit) { Write-Host "  (from commit $commit)" }
Write-Host 'It is listed in Settings > Apps, where you can uninstall it.'
Write-Host 'Your settings and stats are in' (Join-Path $env:APPDATA 'Tinop')
Write-Host 'Look for the gold Tinop icon near the clock (click the ^ arrow if it is hidden).'
