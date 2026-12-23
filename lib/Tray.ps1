# Tinop - Tray.ps1
# The tray icon, its menu, and keeping both up to date.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- tray icon
function New-MarkIcon($colors) {
    $s = [Math]::Max(16, [System.Windows.Forms.SystemInformation]::SmallIconSize.Width)
    $bmp = [Mark]::Render($s, $colors[0], $colors[1])
    [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

function Get-StatusText {
    if ($script:Phase -eq 'Break') { return $(if ($script:BreakIsLong) { 'Longer break in progress' } else { 'Stand-up break in progress' }) }
    if ($script:PausedUntil) { return 'Off until ' + (Format-When $script:PausedUntil) }
    if (-not (Test-ActiveHours)) { return 'Off for now - back at ' + $script:S.ActiveStart }
    if ($script:HeldFor) { return 'Break waiting - ' + (Format-BusyReason $script:HeldFor) }
    $rem = Get-Remaining
    $long = $(if (Test-LongBreakDue) { ' (a longer one)' } else { '' })
    if ($rem -lt 60) { return 'Stand-up in less than a minute' + $long }
    ('Next stand-up in {0} min' -f [int][Math]::Ceiling($rem / 60)) + $long
}

function Show-Balloon([string]$title, [string]$text) {
    if ($script:Headless -or -not $script:Tray) { return }
    try { $script:Tray.ShowBalloonTip(4000, $title, $text, [System.Windows.Forms.ToolTipIcon]::Info) } catch {}
}

function Update-RoutineMenu {
    $mi = $script:MiRoutine; if (-not $mi) { return }
    $mi.DropDownItems.Clear()
    $all = Get-AllRoutines; $cur = Get-CurrentRoutine; $mineShown = $false
    foreach ($k in $all.Keys) {
        $r = $all[$k]
        if ($r.Mine -and -not $mineShown) { [void]$mi.DropDownItems.Add([System.Windows.Forms.ToolStripSeparator]::new()); $mineShown = $true }
        $it = [System.Windows.Forms.ToolStripMenuItem]::new(('{0}  ({1} / {2} min)' -f $r.Name, $r.Interval, $r.Break))
        $it.Tag = $k; $it.ToolTipText = $r.About; $it.Checked = ($k -eq $cur)
        $it.add_Click({ param($s, $e) try { Set-Routine ([string]$s.Tag) } catch { Write-Log "routine: $_" } })
        [void]$mi.DropDownItems.Add($it)
    }
    [void]$mi.DropDownItems.Add([System.Windows.Forms.ToolStripSeparator]::new())
    $cu = [System.Windows.Forms.ToolStripMenuItem]::new('Custom... (make and save your own)')
    $cu.ToolTipText = 'Set your own numbers in Settings, then Save as routine'
    $cu.Checked = ($cur -eq 'custom')
    $cu.add_Click({ try { Show-Settings } catch { Write-Log "settings: $_" } })
    [void]$mi.DropDownItems.Add($cu)
}

function Update-MusicMenu {
    # focus music off: just a way to turn it on. On: Play now and Change music.
    $fm = [bool]$script:S.FocusMusicOn
    if ($script:MiPlayMusic) { $script:MiPlayMusic.Visible = $fm }
    if ($script:MiMusicSet) { $script:MiMusicSet.Text = $(if ($fm) { 'Change music...' } else { 'Turn on focus music...' }) }
    $on = [bool]$script:FolderPlayer
    foreach ($it in @($script:MiSongSep, $script:MiSong, $script:MiPauseSong, $script:MiNextSong, $script:MiStopSong)) { if ($it) { $it.Visible = $on } }
    if (-not $on -or -not $script:MiSong) { return }
    $name = Get-FolderSongName
    $script:MiSong.Text = $(if ($name) { 'Now: ' + $(if ($name.Length -gt 48) { $name.Substring(0, 47) + '...' } else { $name }) } else { 'Tinop is playing your music' })
    $script:MiPauseSong.Text = $(if (Test-FolderMusicPlaying) { 'Pause music' } else { 'Play music' })
}

# The menu follows Windows: dark in dark mode, Windows' own look in light mode and with high contrast.
$script:MenuDark = $null
function Update-MenuLook {
    $dark = $(if ($script:Headless) { [bool]$script:FakeDarkMenu } else { [WinTheme]::AppsDark() -and -not [System.Windows.Forms.SystemInformation]::HighContrast })
    if ($dark -eq $script:MenuDark) { return }
    $script:MenuDark = $dark
    [System.Windows.Forms.ToolStripManager]::Renderer = $(if ($dark) { [DarkMenuRenderer]::new() } else { [System.Windows.Forms.ToolStripProfessionalRenderer]::new() })
    if ($dark) { [System.Windows.Forms.ToolStripManager]::VisualStylesEnabled = $true }
}
function Build-Tray {
    Update-MenuLook
    $script:IconGreen  = New-MarkIcon $LogoGreen
    $script:IconOrange = New-MarkIcon $LogoOrange
    $script:IconGrey   = New-MarkIcon $LogoGrey

    $script:Tray = [System.Windows.Forms.NotifyIcon]::new()
    $script:Tray.Icon = $script:IconGreen
    $script:Tray.Text = 'Tinop'

    $m = [System.Windows.Forms.ContextMenuStrip]::new()
    $script:MiStatus = [System.Windows.Forms.ToolStripMenuItem]::new('Starting...')
    $script:MiStatus.Font = Fnt 9 'Bold'
    $script:MiStatus.Enabled = $false
    $script:MiToday = [System.Windows.Forms.ToolStripMenuItem]::new('Today: -')
    $script:MiToday.Enabled = $false
    $miNow = [System.Windows.Forms.ToolStripMenuItem]::new('Stand up now')
    $miNow.ShortcutKeyDisplayString = Get-HotKeyText 1; $miNow.ShowShortcutKeys = [bool]$miNow.ShortcutKeyDisplayString; $script:MiNow = $miNow
    $miNow.add_Click({ try { Start-Break; Update-Tray } catch { Write-Log "now: $_" } })

    $miPause = [System.Windows.Forms.ToolStripMenuItem]::new('Turn off for a while')
    foreach ($p in @(@('30 minutes', 30), @('1 hour', 60), @('2 hours', 120), @('4 hours', 240))) {
        $it = [System.Windows.Forms.ToolStripMenuItem]::new($p[0])
        $it.Tag = $p[1]
        $it.add_Click({ param($s, $e) try { Set-Pause ([int]$s.Tag) } catch { Write-Log "pause: $_" } })
        [void]$miPause.DropDownItems.Add($it)
    }
    $miMorning = [System.Windows.Forms.ToolStripMenuItem]::new('Until tomorrow morning')
    $miMorning.add_Click({ try { Set-PauseUntil (Get-TomorrowMorning) } catch { Write-Log "pause: $_" } })
    [void]$miPause.DropDownItems.Add($miMorning)
    [void]$miPause.DropDownItems.Add([System.Windows.Forms.ToolStripSeparator]::new())
    $miChoose = [System.Windows.Forms.ToolStripMenuItem]::new('Until a time I choose...')
    $miChoose.add_Click({ try { Show-PauseDialog } catch { Write-Log "pause dialog: $_" } })
    [void]$miPause.DropDownItems.Add($miChoose)
    $script:MiResume = [System.Windows.Forms.ToolStripMenuItem]::new('Turn back on now')
    $script:MiResume.add_Click({ try { Clear-Pause } catch { Write-Log "resume: $_" } })

    # Routine: Tinop's routines, then yours, then Custom - rebuilt each time it opens so new ones show up
    $miRoutine = [System.Windows.Forms.ToolStripMenuItem]::new('Routine')
    $script:MiRoutine = $miRoutine
    Update-RoutineMenu
    $miRoutine.add_DropDownOpening({ try { Update-RoutineMenu } catch { Write-Log "routine menu: $_" } })

    $miMusic = [System.Windows.Forms.ToolStripMenuItem]::new('Focus music')
    $miPlay = [System.Windows.Forms.ToolStripMenuItem]::new('Play now'); $script:MiPlayMusic = $miPlay
    $miPlay.add_Click({ try { Request-FocusMusic 'manual' } catch { Write-Log "focus music: $_" } })
    $miMusicSet = [System.Windows.Forms.ToolStripMenuItem]::new('Change music...'); $script:MiMusicSet = $miMusicSet
    $miMusicSet.add_Click({
        if ($script:MusicSettingsOpen) { return }
        $script:MusicSettingsOpen = $true
        try { [void](Show-MusicSettings $null) } catch { Write-Log "focus music settings: $_" } finally { $script:MusicSettingsOpen = $false }
    })
    [void]$miMusic.DropDownItems.Add($miPlay); [void]$miMusic.DropDownItems.Add($miMusicSet)
    # controls for music Tinop is playing itself (shown only then)
    $script:MiSong = [System.Windows.Forms.ToolStripMenuItem]::new(''); $script:MiSong.Enabled = $false
    $script:MiPauseSong = [System.Windows.Forms.ToolStripMenuItem]::new('Pause music')
    $script:MiPauseSong.add_Click({
        try { if (Test-FolderMusicPlaying) { $script:FolderPlayer.Player.Pause(); Set-UserPausedMusic $true } elseif ($script:FolderPlayer) { $script:FolderPlayer.Player.Play(); Set-UserPausedMusic $false } } catch { Write-Log "music pause: $_" }   # your own pause/play
    })
    $script:MiNextSong = [System.Windows.Forms.ToolStripMenuItem]::new('Next song')
    $script:MiNextSong.add_Click({ try { if ($script:FolderPlayer) { [void]$script:FolderPlayer.List.MoveNext(); $script:FolderPlayer.Player.Play() } } catch { Write-Log "music next: $_" } })
    $script:MiStopSong = [System.Windows.Forms.ToolStripMenuItem]::new('Stop music')
    $script:MiStopSong.add_Click({ try { Stop-FolderMusic; Set-UserPausedMusic $true } catch { Write-Log "music stop: $_" } })   # you stopped it: leave it stopped
    $script:MiSongSep = [System.Windows.Forms.ToolStripSeparator]::new()
    foreach ($it in @($script:MiSongSep, $script:MiSong, $script:MiPauseSong, $script:MiNextSong, $script:MiStopSong)) { [void]$miMusic.DropDownItems.Add($it) }
    $miMusic.add_DropDownOpening({ try { Update-MusicMenu } catch { Write-Log "music menu: $_" } })
    $script:MiMusic = $miMusic
    Update-MusicMenu

    $script:MiPosture = [System.Windows.Forms.ToolStripMenuItem]::new('I''m standing now')
    $script:MiPosture.add_Click({ try { Set-Posture $(if ($script:Posture -eq 'stand') { 'sit' } else { 'stand' }) } catch { Write-Log "posture: $_" } })
    $script:MiWater = [System.Windows.Forms.ToolStripMenuItem]::new('I drank a glass of water')
    $script:MiWater.add_Click({ try { $n = Add-Water; Show-Toast 'Water noted' ("That's {0} today. Nice." -f (Format-Glasses $n)) 5 } catch { Write-Log "water: $_" } })
    $miTip = [System.Windows.Forms.ToolStripMenuItem]::new('Show me a health tip')
    $miTip.add_Click({ try { Show-Toast 'Health tip' (Get-NextTip) 12 } catch { Write-Log "tip: $_" } })
    $miSettings = [System.Windows.Forms.ToolStripMenuItem]::new('Settings...')
    $miSettings.add_Click({ try { Show-Settings } catch { Write-Log "settings: $_" } })
    # updates: "Get Tinop x.y.z..." appears once a newer version is found; "Check for updates" only when there's somewhere to check
    $script:MiUpdate = [System.Windows.Forms.ToolStripMenuItem]::new('Get the new Tinop...')
    $script:MiUpdate.Font = Fnt 9 'Bold'; $script:MiUpdate.Visible = $false
    $script:MiUpdate.add_Click({ try { Open-Update } catch { Write-Log "open update: $_" } })
    $miCheck = [System.Windows.Forms.ToolStripMenuItem]::new("Check for updates (you have $TinopVersion)")
    $miCheck.Visible = Test-UpdatesSetUp
    $miCheck.add_Click({ try { Start-UpdateCheck -Manual } catch { Write-Log "check update: $_" } })
    $miExit = [System.Windows.Forms.ToolStripMenuItem]::new('Exit')
    $miExit.add_Click({
        $r = [System.Windows.Forms.MessageBox]::Show('Turn off stand-up reminders?', 'Tinop', 'YesNo', 'Question', 'Button2')
        if ($r -eq [System.Windows.Forms.DialogResult]::Yes) { [System.Windows.Forms.Application]::Exit() }
    })

    [void]$m.Items.Add($script:MiStatus)
    [void]$m.Items.Add($script:MiToday)
    $miWeek = [System.Windows.Forms.ToolStripMenuItem]::new('Your week...')
    $miWeek.ToolTipText = 'Breaks done, minutes moving and your streak (or just left-click the icon)'
    $miWeek.add_Click({ try { Show-Week } catch { Write-Log "week: $_" } })
    [void]$m.Items.Add($miWeek)
    [void]$m.Items.Add($script:MiUpdate)
    [void]$m.Items.Add([System.Windows.Forms.ToolStripSeparator]::new())
    [void]$m.Items.Add($miNow)
    [void]$m.Items.Add($miPause)
    [void]$m.Items.Add($script:MiResume)
    [void]$m.Items.Add($miRoutine)
    [void]$m.Items.Add($miMusic)
    [void]$m.Items.Add($script:MiPosture)
    [void]$m.Items.Add($script:MiWater)
    [void]$m.Items.Add($miTip)
    [void]$m.Items.Add($miSettings)
    [void]$m.Items.Add($miCheck)
    [void]$m.Items.Add([System.Windows.Forms.ToolStripSeparator]::new())
    [void]$m.Items.Add($miExit)
    $m.add_Opening({ try { Update-MenuLook; Update-Tray -Menu } catch {} })
    $script:Tray.ContextMenuStrip = $m
    $script:Tray.add_MouseClick({
        param($s, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { try { Show-Week } catch { Write-Log "week: $_"; Show-Balloon 'Tinop' (Get-StatusText) } }
    })
    $script:Tray.Visible = -not $script:Headless
}

function Update-Tray([switch]$Menu) {
    if (-not $script:Tray) { return }
    $st = Get-StatusText
    $txt = 'Tinop - ' + $st
    if ($txt.Length -gt 63) { $txt = $txt.Substring(0, 63) }
    if ($script:Tray.Text -ne $txt) { $script:Tray.Text = $txt }   # (only tell Windows when it actually changes)
    if ($script:MiStatus.Text -ne $st) { $script:MiStatus.Text = $st }
    # today's numbers and the streak only show in the menu, so they're worked out when it opens, not every second
    if ($Menu) {
        $td = Get-TodayStats
        $streak = Get-Streak
        $script:MiToday.Text = 'Today: {0} done, {1} skipped   Streak: {2} day{3}' -f $td.Done, $td.Skipped, $streak, $(if ($streak -eq 1) { '' } else { 's' })
        $script:MiWater.Visible = [bool]$script:S.WaterOn
        $script:MiPosture.Visible = [bool]$script:S.StandingDeskOn
        $script:MiPosture.Text = $(if ($script:Posture -eq 'stand') { 'Standing now  -  I''ve sat down' } else { 'Sitting now  -  I''m standing up' })
        $script:MiWater.Text = $(if ($td.Water -gt 0) { 'I drank a glass of water ({0} today)' -f $td.Water } else { 'I drank a glass of water' })
    }
    $script:MiResume.Visible = [bool]$script:PausedUntil
    $script:MiUpdate.Visible = [bool]$script:Update
    if ($script:Update) { $script:MiUpdate.Text = "Get Tinop $($script:Update.Version)..." }
    if ($script:PausedUntil -or -not (Test-ActiveHours)) { $icon = $script:IconGrey }
    elseif ($script:Phase -eq 'Break' -or (Get-Remaining) -le 300) { $icon = $script:IconOrange }
    else { $icon = $script:IconGreen }
    if (-not [object]::ReferenceEquals($script:Tray.Icon, $icon)) { $script:Tray.Icon = $icon }
}

# ---------------------------------------------------------------- keyboard shortcuts (work in any app)
# One for a break now, one to snooze the heads-up or the break on screen (Ctrl+Alt+B and Ctrl+Alt+S unless you
# change them in Settings). A combination that types a letter on your keyboard is never used: on many European
# layouts AltGr is Ctrl+Alt, so Ctrl+Alt+S is how you type a letter there. For that, and for keys that another app
# already has, Tinop uses the same keys with Shift added.
$script:HotKeys = $null
$script:HotKeyPlan = @()
$script:KeysTold = ''           # the taken keys you've been told about (kept in state.json)
$script:FakeTaken = @()         # (for the self-test)
$script:HotKeyActions = @(
    @{ Id = 1; Setting = 'HotKeyBreak';  What = 'a break now' }
    @{ Id = 2; Setting = 'HotKeySnooze'; What = 'snooze' }
)
$script:HotKeyMods = [ordered]@{ Win = 8; Ctrl = 2; Alt = 1; Shift = 4 }   # (Windows' own numbers)
$script:HotKeyNotKeys = @('None', 'ShiftKey', 'ControlKey', 'Menu', 'LWin', 'RWin', 'LShiftKey', 'RShiftKey', 'LControlKey', 'RControlKey', 'LMenu', 'RMenu', 'Capital', 'NumLock', 'Scroll', 'Apps')

# 'Ctrl+Alt+B' -> @{ Mods = 3; Key = B; Text = 'Ctrl+Alt+B' }. Nothing if it isn't a shortcut that can be used:
# it needs Ctrl, Alt or the Windows key (with Shift alone you're just typing) and one ordinary key.
function ConvertFrom-HotKey([string]$text) {
    $parts = @($text.Split('+') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($parts.Count -lt 2) { return }
    $mods = 0
    foreach ($p in $parts[0..($parts.Count - 2)]) {
        $p = $(switch ($p) { 'Control' { 'Ctrl' } 'Windows' { 'Win' } default { $p } })
        $m = @($script:HotKeyMods.Keys | Where-Object { $_ -eq $p })   # (any case)
        if (-not $m) { return }
        $mods = $mods -bor $script:HotKeyMods[$m[0]]
    }
    if (-not ($mods -band 11)) { return }
    $name = $parts[-1]; if ($name -match '^\d$') { $name = 'D' + $name }
    if ($name -match '^\d+$') { return }   # (a number would be read as a key code)
    try { $key = [System.Windows.Forms.Keys][Enum]::Parse([System.Windows.Forms.Keys], $name, $true) } catch { return }
    if (($key -band [System.Windows.Forms.Keys]::Modifiers) -or -not [Enum]::IsDefined([System.Windows.Forms.Keys], $key)) { return }
    if ([string]$key -in $script:HotKeyNotKeys) { return }
    @{ Mods = $mods; Key = $key; Text = Format-HotKey $mods $key }
}
function Format-HotKey([int]$mods, $key) {
    $s = @(foreach ($k in $script:HotKeyMods.Keys) { if ($mods -band $script:HotKeyMods[$k]) { $k } })
    $n = [string]$key; if ($n -match '^D\d$') { $n = $n.Substring(1) }
    ($s + $n) -join '+'
}
# What the shortcut types on the keyboard layout in use, if anything.
function Get-HotKeyTyped($hk) {
    if ($script:Headless) { if ($script:FakeTyped) { return $script:FakeTyped[$hk.Text] }; return $null }
    [SubNative]::ComboTypes([uint32]$hk.Mods, [uint32][int]$hk.Key)
}
# The same keys with Shift added, or nothing if they have it already or that types a letter on this keyboard.
function Add-Shift($hk) {
    if ($hk.Mods -band 4) { return }
    $s = @{ Mods = $hk.Mods -bor 4; Key = $hk.Key; Text = Format-HotKey ($hk.Mods -bor 4) $hk.Key }
    if (-not (Get-HotKeyTyped $s)) { $s }
}
# Which keys each action gets: the ones you chose, or, if they type a letter on this keyboard, the same keys with
# Shift added. Each entry's Note says why, for Settings. -Try only works it out.
function Resolve-HotKeys([string[]]$wants, [switch]$Try) {
    $plan = @()
    for ($i = 0; $i -lt $script:HotKeyActions.Count; $i++) {
        $a = $script:HotKeyActions[$i]
        $want = $(if ($wants) { [string]$wants[$i] } else { [string]$script:S[$a.Setting] }).Trim()
        $p = @{ Id = $a.Id; What = $a.What; Want = $want; Use = $null; Note = ''; Taken = '' }
        $hk = ConvertFrom-HotKey $want
        if (-not $want) { }
        elseif (-not $hk) { $p.Note = "$want can't be a shortcut: use Ctrl, Alt or the Windows key with one other key" }
        else {
            $typed = Get-HotKeyTyped $hk
            if (-not $typed) { $p.Use = $hk }
            else {
                $alt = Add-Shift $hk
                if ($alt) { $p.Use = $alt; $p.Note = "$($hk.Text) types `"$typed`" on your keyboard, so Tinop uses $($alt.Text) for $($a.What)" }
                else { $p.Note = "$($hk.Text) types `"$typed`" on your keyboard, so it isn't used. Pick other keys for $($a.What)" }
            }
        }
        $plan += $p
    }
    if ($plan[0].Use -and $plan[1].Use -and $plan[0].Use.Text -eq $plan[1].Use.Text) { $plan[1].Use = $null; $plan[1].Note = "$($plan[0].Use.Text) is already the shortcut for a break" }
    if (-not $Try) { $script:HotKeyPlan = $plan }
    $plan
}
# The keys in use for an action (1 a break now, 2 snooze), or '' if it has none.
function Get-HotKeyText([int]$id) { foreach ($p in $script:HotKeyPlan) { if ($p.Id -eq $id -and $p.Use) { return $p.Use.Text } }; '' }
# Asks Windows for the keys; $false if another app has them.
function Register-HotKey([int]$id, $hk) {
    if ($script:Headless) { return $script:FakeTaken -notcontains $hk.Text }
    $script:HotKeys.Add($id, $hk.Mods, $hk.Key)
}
function Start-HotKeys {
    if ($script:S.HotKeysOn) { $plan = Resolve-HotKeys } else { $script:HotKeyPlan = @(); $plan = @() }
    try {
        if ($script:Headless) { }
        elseif ($script:HotKeys) { $script:HotKeys.Clear() }
        else {
            $script:HotKeys = [HotKeys]::new()
            $script:HotKeys.add_Pressed({ try { Invoke-HotKey $script:HotKeys.LastId } catch { Write-Log "shortcut: $_" } })
        }
        foreach ($p in $plan) {
            if (-not $p.Use -or (Register-HotKey $p.Id $p.Use)) { continue }
            $alt = Add-Shift $p.Use; $p.Taken = $p.Use.Text; $p.Use = $null
            if ($alt -and @($plan | Where-Object { $_.Use -and $_.Use.Text -eq $alt.Text }).Count -eq 0 -and (Register-HotKey $p.Id $alt)) {
                $p.Use = $alt; $p.Note = "$($p.Taken) is already used by another app, so Tinop uses $($alt.Text) for $($p.What)"
            } else { $p.Note = "$($p.Taken) is already used by another app. Pick other keys for $($p.What)" }
        }
    } catch { Write-Log "shortcuts: $_" }
    foreach ($p in $plan) { if ($p.Note) { Write-Log "shortcut: $($p.Note)" } }
    if ($script:MiNow) { $b = Get-HotKeyText 1; $script:MiNow.ShortcutKeyDisplayString = $b; $script:MiNow.ShowShortcutKeys = [bool]$b }
}
# News for the note at start: keys that another app has. Said once, until that changes.
function Get-HotKeyNews {
    $taken = @($script:HotKeyPlan | Where-Object { $_.Taken }); $now = @($taken | ForEach-Object { $_.Taken }) -join ', '
    if ($now -eq $script:KeysTold) { return '' }
    $script:KeysTold = $now; Save-State
    @($taken | ForEach-Object { ' ' + $_.Note + '.' }) -join ''
}
function Invoke-HotKey([int]$id) {
    if ($id -eq 1) {
        if ($script:Phase -ne 'Break') { Start-Break; Update-Tray }
    } elseif ($id -eq 2) {
        if ($script:Phase -eq 'Break' -or $script:Phase -eq 'Warning') {
            if ($script:SnoozesUsed -ge [int]$script:S.MaxSnoozes) { Show-Toast 'No snoozes left' 'This break is one to take. It will be quick.' 5 }
            else { Invoke-Snooze }
        } else { Show-Toast 'Nothing to snooze yet' (Get-StatusText) 5 }
    }
}