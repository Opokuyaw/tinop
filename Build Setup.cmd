@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build Setup.ps1" %*
pause
