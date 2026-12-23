# Tinop - reminds you to stand up and move.
# Lives in the system tray (the gold icon near the clock). Right-click it for options, left-click for your week.
#
# This file starts Tinop. The app itself is in the lib folder, one file per part:
#   Native.ps1          compiled helpers: idle time, calls and full-screen checks, the logo, sounds
#   Look.ps1            where files live, scaling, fonts, colours, tips and activities
#   Files.ps1           saving and reading those files so a power cut can't lose them
#   Settings.ps1        settings, routines and stats
#   Sounds.ps1          Tinop's own sounds
#   Media.ps1           pausing videos and music for breaks, and focus music
#   Calendar.ps1        your calendar link: meetings, so breaks come before them, not during
#   Cycle.ps1           the sitting/break timer, being away or busy, turning Tinop off
#   Popups.ps1          the small note, "Your week" and the heads-up
#   BreakScreen.ps1     the full-screen break and its animations
#   Errors.ps1          what happens when something goes wrong, and when Windows shuts down
#   SettingsWindow.ps1  the Settings and Focus music windows, and Tinop's small box for questions
#   Updates.ps1         the once-a-day "is there a newer Tinop?" check
#   Tray.ps1            the tray icon and its menu
#   SelfTest.ps1        checks run by "Tinop.ps1 -SmokeTest"
#
# Scope - what Tinop is for, so it stays small and dependable:
#   The core is getting you up regularly: the timer, the heads-up, the break screen, longer breaks, waiting
#   during calls, routines and "Your week". Changes there come first and must keep the self-test passing.
#   Focus music is an optional extra: off by default, out of the way until you switch it on, and it must
#   never get in the way of a break. New features need a clear reason; prefer making the core better.
param([switch]$SmokeTest, [string]$ExportIcon)

# This version of Tinop. Raise it before building a new setup file (Build Setup.cmd): major.minor.patch.
$TinopVersion = '1.1.0'
# Where new versions are published: the GitHub repository as "owner/name" (its Releases page).
# Empty = the update check is off.
$UpdateRepo = 'Opokuyaw/tinop'

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
# errors in a window come to Tinop (see Errors.ps1), not to Windows' own "unhandled exception" box
[System.Windows.Forms.Application]::SetUnhandledExceptionMode('CatchException')

$ScriptDir = Split-Path -Parent $PSCommandPath
$LibDir = Join-Path $ScriptDir 'lib'
# Loaded in this order, into this script's scope: each part can use everything loaded before it.
$TinopParts = @('Native', 'Look', 'Files', 'Settings', 'Sounds', 'Media', 'Calendar', 'Cycle', 'Popups', 'BreakScreen', 'Errors', 'SettingsWindow', 'Updates', 'Tray')
foreach ($part in $TinopParts) {
    $file = Join-Path $LibDir "$part.ps1"
    if (-not (Test-Path -LiteralPath $file)) {
        $msg = "Tinop can't start because a part of it is missing:`n$file`n`nKeep the lib folder next to Tinop.ps1, then run Install Tinop.cmd again."
        if ($SmokeTest -or $ExportIcon) { throw $msg }
        [void][System.Windows.Forms.MessageBox]::Show($msg, 'Tinop'); return
    }
    . $file
    # the installer asks for just the icon file: make it and stop
    if ($part -eq 'Look' -and $ExportIcon) { [Mark]::SaveIco($ExportIcon, $LogoGreen[0], $LogoGreen[1]); return }
}

# ---------------------------------------------------------------- start
# One Tinop at a time. (Looked at before any file is read, so a second one can't get in the way of the first.)
if (-not $SmokeTest) {
    $createdNew = $false
    $script:Mutex = New-Object System.Threading.Mutex -ArgumentList $true, 'Local\Tinop', ([ref]$createdNew)
    if (-not $createdNew) {
        [void](Show-Box $null 'Tinop is already running. Look for the gold T icon near the clock (you may need to click the ^ arrow).')
        return
    }
}

$script:Stats = Read-Stats
$script:S = Read-Settings
$script:Phase = 'Sitting'
$script:PausedUntil = $null
$script:AllowBreakClose = $false
$script:SettingsOpen = $false
$script:WarnForm = $null
$script:BreakForms = $null
$script:BreakUI = $null
$script:BreakActive = $false
$script:FakeIdle = 0
$script:PauseWarned = $false
$script:ToastForm = $null
Reset-Cycle
$script:LastTick = [DateTime]::UtcNow
try { Initialize-Sounds } catch { Write-Log "sounds: $_" }


if ($SmokeTest) { . (Join-Path $LibDir 'SelfTest.ps1'); return }

$cantGoOn = $false
try {
    Write-Log "started: Tinop $TinopVersion"
    Start-ErrorHandling
    Start-SessionWatch
    try { Initialize-Wpf } catch { Write-Log ('wpf helper: ' + $_) }
    Initialize-Media
    Build-Tray
    if (-not $script:SettingsFound) { Show-Settings -FirstRun }
    Reset-Cycle
    Read-State   # still off from before a restart? stay off until the time that was set
    Update-Tray

    $script:Clock = [System.Windows.Forms.Timer]::new()
    $script:Clock.Interval = 1000
    $script:Clock.add_Tick({
        try { Invoke-Tick } catch { Invoke-UnexpectedError $_.Exception 'the timer' }
        Invoke-RestartWhenWanted
    })
    $script:Clock.Start()
    Start-HotKeys       # a break now / snooze, in any app (Ctrl+Alt+B / Ctrl+Alt+S unless changed)
    $hello = Get-StartNote
    Show-Toast $hello.Title $hello.Text $hello.Seconds -ByItself:([bool]$hello.ByItself)

    $warm = [System.Windows.Forms.Timer]::new(); $warm.Interval = 4000
    $warm.add_Tick({ $warm.Stop(); Invoke-WarmUp })
    $warm.Start()
    Start-CalendarTimer   # reads your calendar link every 15 minutes (does nothing until it's set)
    Start-UpdateTimer   # the once-a-day "newer Tinop?" check (does nothing until $UpdateRepo is set)

    [System.Windows.Forms.Application]::Run()
} catch {
    Write-Log ('stopped by an error: ' + $_.Exception.Message + ' ' + ($_.InvocationInfo.PositionMessage -replace '\s*\r?\n\s*', ' '))
    $script:CloseReason = 'an error it could not get past'
    $script:RestartNow = Test-MayRestart; $cantGoOn = -not $script:RestartNow
} finally {
    try { $script:Clock.Stop() } catch {}
    Save-Stats                           # the last few minutes of sitting time
    try { Stop-FolderMusic; Restore-MusicWindow } catch {}
    try { $script:Tray.Visible = $false; $script:Tray.Dispose() } catch {}
    try { $script:HotKeys.Dispose() } catch {}
    Write-Log "closed: $(if ($script:CloseReason) { $script:CloseReason } else { 'you chose Exit' })"
    try { $script:Mutex.ReleaseMutex(); $script:Mutex.Dispose() } catch {}      # (let go of completely, or a new Tinop thinks this one is still running)
}
if ($script:RestartNow) { Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -ArgumentList "`"$Launcher`"" }
elseif ($cantGoOn) { [void][System.Windows.Forms.MessageBox]::Show("Tinop had to close: something keeps going wrong. Your history and settings are saved.`n`nStart it again from the Start menu. What went wrong is written down in:`n$LogPath", 'Tinop') }
