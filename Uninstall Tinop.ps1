# Uninstalls Tinop: stops it, and removes the installed copy (%LOCALAPPDATA%\Programs\Tinop), its shortcuts and
# its entry in Settings > Apps. This is what Settings > Apps > Tinop > Uninstall runs.
# Kept: your settings and stats (%APPDATA%\Tinop), and your working folder (e.g. D:\Tinop) if you have one.
# -Quiet skips the "done" message at the end.
param([switch]$Quiet)
$ErrorActionPreference = 'Continue'
$dest = Join-Path $env:LOCALAPPDATA 'Programs\Tinop'
$data = Join-Path $env:APPDATA 'Tinop'
Set-Location $env:TEMP    # not inside the folder that's about to go

# stop Tinop (matches the app's own file name exactly, so this script never stops itself)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match '\\Tinop\.ps1' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 800

foreach ($folder in @([Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Startup'))) {
    $p = Join-Path $folder 'Tinop.lnk'
    if (Test-Path $p) { Remove-Item $p -Force }
}
foreach ($k in 'Tinop', 'Tinop_is1') {   # this one, and the one TinopSetup.exe makes
    Remove-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$k" -Recurse -Force -ErrorAction SilentlyContinue
}

# the installed copy - only ever this exact folder, never the working folder this might have been run from
if (Test-Path -LiteralPath $dest) {
    for ($i = 0; $i -lt 5 -and (Test-Path -LiteralPath $dest); $i++) {
        try { Remove-Item -LiteralPath $dest -Recurse -Force -ErrorAction Stop } catch { Start-Sleep -Milliseconds 600 }
    }
}
$left = Test-Path -LiteralPath $dest

$msg = 'Tinop has been uninstalled.' + "`n`n" + "Your settings and stats are kept in:`n$data`n(delete that folder too if you want them gone)."
if ($left) { $msg += "`n`nSome files in $dest were still in use and were left behind; you can delete that folder." }
if ($Quiet) { Write-Host $msg }
else {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show($msg, 'Tinop')
}
