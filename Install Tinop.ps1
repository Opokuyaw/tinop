# Sets up Tinop to run from this folder (no admin needed).
# Keep this folder where it is: the shortcuts point here. If you move it, run Install Tinop.cmd again.
$ErrorActionPreference = 'Stop'
$dir = $PSScriptRoot
$vbs = Join-Path $dir 'Tinop.vbs'
$ico = Join-Path $dir 'Tinop.ico'
# Tinop.ps1 loads the rest of the app from the lib folder next to it
if (-not (Test-Path (Join-Path $dir 'lib\Tray.ps1'))) {
    Write-Host "The lib folder is missing from $dir. Copy the whole Tinop folder (with lib inside), then run Install Tinop.cmd again." -ForegroundColor Red
    return
}

# Stop any copy that is running - including the old StandUp Buddy - so the new one starts cleanly.
# (Matches the app's own file name exactly - "\Tinop.ps1" - so this installer never stops itself.)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.ProcessId -ne $PID -and ($_.CommandLine -match '\\Tinop\.ps1' -or $_.CommandLine -match '\\StandUpBuddy\.ps1') } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 800

& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'Tinop.ps1') -ExportIcon $ico

$sh = New-Object -ComObject WScript.Shell
$programs = [Environment]::GetFolderPath('Programs')
$desktop  = [Environment]::GetFolderPath('Desktop')
$startDir = [Environment]::GetFolderPath('Startup')

# Remove shortcuts left over from when the app was called StandUp Buddy.
# Remember whether it was set to start with Windows, and keep that.
$hadStartup = (Test-Path (Join-Path $startDir 'StandUp Buddy.lnk')) -or (Test-Path (Join-Path $startDir 'Tinop.lnk'))
foreach ($folder in @($programs, $desktop, $startDir)) {
    $old = Join-Path $folder 'StandUp Buddy.lnk'
    if (Test-Path $old) { Remove-Item $old -Force }
}

$folders = @($programs, $desktop)
if ($hadStartup) { $folders += $startDir }
foreach ($folder in $folders) {
    $l = $sh.CreateShortcut((Join-Path $folder 'Tinop.lnk'))
    $l.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
    $l.Arguments = '"' + $vbs + '"'
    $l.WorkingDirectory = $dir
    if (Test-Path $ico) { $l.IconLocation = $ico + ',0' }
    $l.Description = 'Tinop - stand-up reminders'
    $l.Save()
}

# Remove the old app folders. These are only the ones Tinop itself created before the rename.
$oldRoot = Join-Path (Split-Path $dir -Parent) 'StandUp Buddy'
$oldFolders = @(
    (Join-Path $env:LOCALAPPDATA 'StandUpBuddy'),
    (Join-Path $oldRoot 'StandUpBuddy'),
    (Join-Path $oldRoot 'Tinop')
)
foreach ($old in $oldFolders) {
    if ((Test-Path $old) -and ($old -ne $dir)) { Remove-Item $old -Recurse -Force -ErrorAction SilentlyContinue }
}
# ...and the old "StandUp Buddy" folder itself, but only if nothing else is left in it.
if ((Test-Path $oldRoot) -and -not (Get-ChildItem -LiteralPath $oldRoot -Force -ErrorAction SilentlyContinue)) {
    Remove-Item -LiteralPath $oldRoot -Force -ErrorAction SilentlyContinue
}

Start-Process -FilePath (Join-Path $env:WINDIR 'System32\wscript.exe') -ArgumentList ('"' + $vbs + '"')
Write-Host ''
Write-Host 'Tinop is set up and running from:'
Write-Host "  $dir"
if (Test-Path $oldRoot) { Write-Host "Note: the old folder $oldRoot still has other files in it, so it was left in place." }
Write-Host 'Look for the gold Tinop icon near the clock (click the ^ arrow if it is hidden).'
