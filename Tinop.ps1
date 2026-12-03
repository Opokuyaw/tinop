# Tinop - reminds you to stand up and move.
# Lives in the system tray (the gold icon near the clock). Right-click it for options, left-click for your week.
#
# This file starts Tinop. The app itself is in the lib folder, one file per part:
#   Native.ps1          compiled helpers: idle time, calls and full-screen checks, the logo, sounds
#   Look.ps1            where files live, scaling, fonts, colours, tips and activities
#   Settings.ps1        settings, routines and stats
#   Sounds.ps1          Tinop's own sounds
#   Media.ps1           pausing videos and music for breaks, and focus music
#   Calendar.ps1        your calendar link: meetings, so breaks come before them, not during
#   Cycle.ps1           the sitting/break timer, being away or busy, turning Tinop off
#   Popups.ps1          the small note, "Your week" and the heads-up
#   BreakScreen.ps1     the full-screen break and its animations
#   SettingsWindow.ps1  the Settings and Focus music windows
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
$TinopVersion = '1.0.2'
# Where new versions are published: the GitHub repository as "owner/name" (its Releases page).
# Empty = the update check is off.
$UpdateRepo = 'Opokuyaw/tinop'

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ScriptDir = Split-Path -Parent $PSCommandPath
$LibDir = Join-Path $ScriptDir 'lib'
# Loaded in this order, into this script's scope: each part can use everything loaded before it.
$TinopParts = @('Native', 'Look', 'Settings', 'Sounds', 'Media', 'Calendar', 'Cycle', 'Popups', 'BreakScreen', 'SettingsWindow', 'Updates', 'Tray')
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

$createdNew = $false
$script:Mutex = New-Object System.Threading.Mutex -ArgumentList $true, 'Local\Tinop', ([ref]$createdNew)
if (-not $createdNew) {
    [void][System.Windows.Forms.MessageBox]::Show('Tinop is already running. Look for the gold T icon near the clock (you may need to click the ^ arrow).', 'Tinop')
    return
}

try { Initialize-Wpf } catch { Write-Log ('wpf helper: ' + $_) }
Initialize-Media
$firstRun = -not (Test-Path $SettingsPath)
Build-Tray
if ($firstRun) { Show-Settings -FirstRun }
Reset-Cycle
Read-State   # still off from before a restart? stay off until the time that was set
Update-Tray

$script:Clock = [System.Windows.Forms.Timer]::new()
$script:Clock.Interval = 1000
$script:Clock.add_Tick({
    try { Invoke-Tick }
    catch { Write-Log ('tick: ' + $_.Exception.Message + ' ' + $_.InvocationInfo.PositionMessage) }
})
$script:Clock.Start()
if ($script:PausedUntil) { Show-Toast ('Tinop is off until ' + (Format-When $script:PausedUntil)) 'It will turn back on by itself. Right-click the icon near the clock to turn it on sooner.' }
else { Show-Toast 'Tinop is on' ('I will remind you to stand every {0} min. Right-click the icon near the clock for options.' -f $script:S.IntervalMinutes) }

$warm = [System.Windows.Forms.Timer]::new(); $warm.Interval = 4000
$warm.add_Tick({ $warm.Stop(); Invoke-WarmUp })
$warm.Start()
Start-CalendarTimer   # reads your calendar link every 15 minutes (does nothing until it's set)
Start-HotKeys       # a break now / snooze, in any app (Ctrl+Alt+B / Ctrl+Alt+S unless changed)
Start-UpdateTimer   # the once-a-day "newer Tinop?" check (does nothing until $UpdateRepo is set)

[System.Windows.Forms.Application]::Run()

$script:Clock.Stop()
try { Save-Stats } catch {}          # the last few minutes of sitting time
try { Stop-FolderMusic } catch {}
$script:Tray.Visible = $false
if ($script:HotKeys) { try { $script:HotKeys.Dispose() } catch {} }
$script:Tray.Dispose()
try { $script:Mutex.ReleaseMutex() } catch {}
