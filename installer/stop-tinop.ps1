# Stops a running Tinop, so TinopSetup.exe can replace or remove its files.
# (Matches the app's own file name exactly - "\Tinop.ps1" - so this never stops anything else.)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match '\\Tinop\.ps1' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 800
