; Tinop's setup file (TinopSetup-<version>.exe), built with Inno Setup by "Build Setup.cmd".
; Installs for the current user only (no admin), into the same folder Install Tinop.cmd uses, and upgrades
; in place when run again with a newer version. Settings and stats (%APPDATA%\Tinop) are never touched.
; The build passes in: AppVersion, SourceDir (the Tinop folder), OutputDir, IconFile.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId=Tinop
AppName=Tinop
AppVersion={#AppVersion}
AppVerName=Tinop {#AppVersion}
AppPublisher=Tinop
AppComments=Reminds you to stand up and move
VersionInfoVersion={#AppVersion}
VersionInfoDescription=Tinop setup
SourceDir={#SourceDir}
OutputDir={#OutputDir}
OutputBaseFilename=TinopSetup-{#AppVersion}
SetupIconFile={#IconFile}
UninstallDisplayIcon={app}\Tinop.ico
UninstallDisplayName=Tinop
DefaultDirName={localappdata}\Programs\Tinop
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
CloseApplications=no
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "startup"; Description: "Start Tinop when Windows starts (recommended)"
Name: "desktopicon"; Description: "Put a Tinop shortcut on the desktop"

[InstallDelete]
; a fresh lib folder each time, so files removed in a new version don't linger
Type: filesandordirs; Name: "{app}\lib"
Type: filesandordirs; Name: "{app}\fonts"

[Files]
Source: "installer\stop-tinop.ps1"; Flags: dontcopy
Source: "Tinop.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "Tinop.vbs"; DestDir: "{app}"; Flags: ignoreversion
Source: "lib\*.ps1"; DestDir: "{app}\lib"; Flags: ignoreversion
; Poppins, Tinop's brand font, used by Tinop only (not installed into Windows), with its licence
Source: "fonts\*"; DestDir: "{app}\fonts"; Flags: ignoreversion
Source: "installer\stop-tinop.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#IconFile}"; DestDir: "{app}"; DestName: "Tinop.ico"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Tinop"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\Tinop.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\Tinop.ico"; Comment: "Tinop - stand-up reminders"
Name: "{userstartup}\Tinop"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\Tinop.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\Tinop.ico"; Comment: "Tinop - stand-up reminders"; Tasks: startup
Name: "{userdesktop}\Tinop"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\Tinop.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\Tinop.ico"; Comment: "Tinop - stand-up reminders"; Tasks: desktopicon

[Run]
Filename: "{sys}\wscript.exe"; Parameters: """{app}\Tinop.vbs"""; Description: "Start Tinop now"; Flags: postinstall nowait

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\stop-tinop.ps1"""; Flags: runhidden waituntilterminated; RunOnceId: "StopTinop"

[UninstallDelete]
; everything in Tinop's own program folder (settings and stats live elsewhere and are kept)
Type: filesandordirs; Name: "{app}"

[Code]
// Stop a running Tinop before its files are replaced.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  rc: Integer;
begin
  ExtractTemporaryFile('stop-tinop.ps1');
  Exec('powershell.exe', '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + ExpandConstant('{tmp}\stop-tinop.ps1') + '"',
    '', SW_HIDE, ewWaitUntilTerminated, rc);
  Result := '';
end;

// If Tinop was installed before with Install Tinop.cmd, remove that Apps entry, so Tinop is only listed once.
procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\Tinop');
end;
