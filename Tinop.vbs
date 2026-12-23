' Starts Tinop without a console window.
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
' Started by a 32-bit program, such as the setup file? Then use the 64-bit PowerShell all the same: Windows gives a 32-bit
' one the wrong "Program Files" folder, and it wouldn't find your music app. (Only 32-bit programs can see Sysnative.)
ps = sh.ExpandEnvironmentStrings("%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe")
If Not fso.FileExists(ps) Then ps = "powershell.exe"
sh.Run """" & ps & """ -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\Tinop.ps1""", 0, False
