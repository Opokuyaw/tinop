# Stops Tinop and removes its shortcuts. The files in this folder are left alone;
# delete the folder yourself if you want them gone.
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match '\\Tinop\.ps1' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
foreach ($folder in @([Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Startup'))) {
    $p = Join-Path $folder 'Tinop.lnk'
    if (Test-Path $p) { Remove-Item $p -Force }
}
Write-Host 'Tinop stopped and its shortcuts removed. Your settings and stats are kept in' (Join-Path $env:APPDATA 'Tinop')
