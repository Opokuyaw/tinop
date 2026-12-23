# Tinop - Settings.ps1
# Settings (settings.json), routines (built-in and your own) and stats (stats.json).
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- settings
$script:Defaults = [ordered]@{
    IntervalMinutes   = 30
    BreakMinutes      = 2
    LongBreakOn       = $true
    LongBreakEvery    = 4
    LongBreakMinutes  = 10
    WarnSeconds       = 60
    SnoozeMinutes     = 5
    MaxSnoozes        = 2
    IdleResetMinutes  = 5
    AwayOnlyCountdown = $true
    Sound             = $true
    TickSound         = $true
    TickStyle         = 'clock'
    TickWholeHeadsUp  = $false
    TipsOn            = $true
    PauseMedia        = $true
    PauseMusicToo     = $false
    ResumeMedia       = $true
    FocusMusicOn      = $false
    FocusMusic        = ''
    FocusMusicWhen    = 'login'
    FocusMusicStart   = 'playlist'
    FocusMusicVolume  = 60
    Volume            = 70
    HoldWhenBusy      = $true
    NaturalPause      = $true
    DailyGoal         = 8
    WaterOn           = $true
    EndOfDayOn        = $true
    EndOfDayHours     = 8
    HotKeysOn         = $true
    HotKeyBreak       = 'Ctrl+Alt+B'
    HotKeySnooze      = 'Ctrl+Alt+S'
    BreakAllScreens   = $true
    RespectDnd        = $true
    StandingDeskOn    = $false
    DeskSitMinutes    = 45
    DeskStandMinutes  = 15
    EyeBreaksOn       = $false
    EyeMinutes        = 20
    ReducedMotion     = 'auto'   # 'auto' follows Windows' animation setting; 'on' or 'off' once you choose
    CalendarOn        = $false
    CalendarUrl       = ''
    CalendarLead      = 10
    ActiveHoursOn     = $false
    ActiveStart       = '07:00'
    ActiveEnd         = '22:00'
    MyRoutines        = @()
    UpdateCheck       = $true
    LastUpdateCheck   = ''
}
# ---------------------------------------------------------------- routines: ready-made work rhythms
# Picking one fills in the schedule numbers; changing any of those numbers makes it "Custom".
$script:Routines = [ordered]@{
    balanced = @{ Name = 'Balanced';    Interval = 30; Break = 2;  LongEvery = 4; LongMin = 10; About = '30 min sitting, 2 min stand-up. Every 4th break is a 10 min rest. A good everyday rhythm.' }
    pomodoro = @{ Name = 'Pomodoro';    Interval = 25; Break = 5;  LongEvery = 4; LongMin = 15; About = '25 min focus, 5 min break. Every 4th break is a 15 min rest. The classic study and work method.' }
    deep     = @{ Name = 'Deep focus';  Interval = 50; Break = 10; LongEvery = 3; LongMin = 20; About = '50 min focus blocks, 10 min breaks. Every 3rd break is a 20 min rest. For coding, writing and design.' }
    move     = @{ Name = 'Move often';  Interval = 20; Break = 2;  LongEvery = 6; LongMin = 10; About = '20 min sitting, 2 min moving. Every 6th break is a 10 min rest. Kind to a sore back or neck.' }
    light    = @{ Name = 'Light touch'; Interval = 45; Break = 3;  LongEvery = 3; LongMin = 10; About = '45 min sitting, 3 min break. Every 3rd break is a 10 min rest. Fewer interruptions on busy days.' }
}
foreach ($r in $script:Routines.Values) { $r.LongOn = $true; $r.Mine = $false }
$script:CustomAbout = 'Your own mix. Set the numbers below however you like, then Save as routine to keep it.'
$script:MaxMyRoutines = 12

# Your own routines are kept in settings.json as a list of { Name, Interval, Break, LongOn, LongEvery, LongMin }.
function Get-MyRoutines { @($script:S.MyRoutines | Where-Object { $_ -and $_.Name }) }
function Format-RoutineAbout($r) {
    $s = '{0} min sitting, {1} min break.' -f $r.Interval, $r.Break
    $n = [int]$r.LongEvery
    $ord = "$n" + $(if ($n % 100 -in 11, 12, 13) { 'th' } else { switch ($n % 10) { 1 { 'st' } 2 { 'nd' } 3 { 'rd' } default { 'th' } } })
    if ($r.LongOn) { $s += ' Every {0} break is a {1} min rest.' -f $ord, $r.LongMin } else { $s += ' No longer breaks.' }
    $s
}
# Every routine, built-in ones first: key -> routine. Keys of your own routines start with 'my:'.
function Get-AllRoutines {
    $all = [ordered]@{}
    foreach ($k in $script:Routines.Keys) { $all[$k] = $script:Routines[$k] }
    foreach ($m in Get-MyRoutines) {
        $all['my:' + $m.Name] = @{ Name = [string]$m.Name; Interval = [int]$m.Interval; Break = [int]$m.Break; LongOn = [bool]$m.LongOn
            LongEvery = [int]$m.LongEvery; LongMin = [int]$m.LongMin; Mine = $true; About = 'Your routine: ' + (Format-RoutineAbout $m) }
    }
    $all
}
# Which routine these schedule numbers match, or 'custom'.
function Get-RoutineKey($interval, $break, $longOn, $every, $longMin) {
    $all = Get-AllRoutines
    foreach ($k in $all.Keys) {
        $r = $all[$k]
        if ([int]$interval -ne $r.Interval -or [int]$break -ne $r.Break -or [bool]$longOn -ne $r.LongOn) { continue }
        if (-not $longOn -or ([int]$every -eq $r.LongEvery -and [int]$longMin -eq $r.LongMin)) { return $k }
    }
    'custom'
}
function Get-CurrentRoutine { Get-RoutineKey $script:S.IntervalMinutes $script:S.BreakMinutes $script:S.LongBreakOn $script:S.LongBreakEvery $script:S.LongBreakMinutes }
# Saves (or replaces) one of your routines. Returns an error message, or nothing when it worked.
function Save-MyRoutine([string]$name, $interval, $break, $longOn, $every, $longMin) {
    $name = $name.Trim()
    if (-not $name) { return 'Please type a name.' }
    if ($name.Length -gt 30) { return 'Please use a shorter name (30 letters or fewer).' }
    foreach ($r in $script:Routines.Values) { if ($r.Name -eq $name) { return "'$name' is one of Tinop's own routines. Please pick another name." } }
    $list = [System.Collections.ArrayList]@(Get-MyRoutines | Where-Object { $_.Name -ne $name })
    $same = Get-RoutineKey $interval $break $longOn $every $longMin
    if ($same -ne 'custom' -and $same -ne ('my:' + $name)) { return "These numbers are already the '$((Get-AllRoutines)[$same].Name)' routine." }
    if ($list.Count -ge $script:MaxMyRoutines) { return "You can keep up to $($script:MaxMyRoutines) routines. Delete one first." }
    [void]$list.Add([pscustomobject]@{ Name = $name; Interval = [int]$interval; Break = [int]$break; LongOn = [bool]$longOn; LongEvery = [int]$every; LongMin = [int]$longMin })
    $script:S.MyRoutines = @($list)
    Save-Settings
}
function Remove-MyRoutine([string]$name) {
    $script:S.MyRoutines = @(Get-MyRoutines | Where-Object { $_.Name -ne $name })
    Save-Settings
}
# Switches to a routine straight away (from the tray menu).
function Set-Routine([string]$key) {
    $r = (Get-AllRoutines)[$key]; if (-not $r) { return }
    $script:S.IntervalMinutes = $r.Interval; $script:S.BreakMinutes = $r.Break
    $script:S.LongBreakOn = $r.LongOn; $script:S.LongBreakEvery = $r.LongEvery; $script:S.LongBreakMinutes = $r.LongMin
    Save-Settings
    Update-CycleTarget
    Show-Toast ('Routine: ' + $r.Name) $r.About 8
    Update-Tray
}
# After the schedule changes, the current sitting time carries over to the new interval.
function Update-CycleTarget {
    if ($script:Phase -eq 'Break') { return }
    $script:TargetSeconds = [double]$script:S.IntervalMinutes * 60
    if ($script:TargetSeconds - $script:SatSeconds -lt 120) { $script:TargetSeconds = $script:SatSeconds + 120 }
    if ($script:Phase -eq 'Warning') { Hide-Warning; $script:Phase = 'Sitting' }
}

$script:SettingsFound = $false     # were there saved settings? (if not, this is Tinop's first run)
function Read-Settings {
    $s = [ordered]@{}
    foreach ($k in $script:Defaults.Keys) { $s[$k] = $script:Defaults[$k] }
    $r = Read-JsonFile $SettingsPath -Daily
    $script:SettingsFound = [bool]$r
    Add-FileNote $r 'Your settings are safe' "Your settings couldn't be read" 'The file got damaged and there was no copy to go back to, so Tinop is using its usual settings. Have a look in Settings.'
    if ($r.Data) {
        $j = $r.Data
        foreach ($p in $j.PSObject.Properties) { if ($s.Contains($p.Name)) { $s[$p.Name] = ConvertTo-Setting $p.Value $script:Defaults[$p.Name] } }
        # older versions only had a tick on/off switch
        if ($j.PSObject.Properties.Name -notcontains 'TickStyle' -and $j.TickSound -eq $false) { $s.TickStyle = 'none' }
        if (-not $script:TickStyles.Contains([string]$s.TickStyle)) { $s.TickStyle = 'clock' }
    }
    $s
}
# A saved value, if it's the kind of value this setting holds; otherwise the usual one. (A word where a number belongs
# would stop Tinop from starting.)
function ConvertTo-Setting($value, $default) {
    if ($default -is [array]) {                                  # your routines: each needs a name and its numbers
        return , @($value | Where-Object { $_.Name -and @(@($_.Interval, $_.Break, $_.LongEvery, $_.LongMin) | Where-Object { $_ -isnot [int] }).Count -eq 0 })
    }
    if ($default -is [bool]) { return $(if ($value -is [bool]) { $value } else { $default }) }
    if ($default -is [int]) { $n = 0; if ([int]::TryParse([string]$value, [ref]$n)) { return $n }; return $default }
    if ($value -is [string]) { $value } else { $default }
}
function Save-Settings {
    try { Save-JsonFile $SettingsPath $script:S -Daily } catch { Write-Log "settings write: $_" }
}

# Less motion: no drifting lights, particles, hopping or confetti, and windows appear without sliding.
$script:MotionAt = [DateTime]::MinValue; $script:WindowsAnimOff = $false; $script:FakeAnimOff = $false
function Test-WindowsAnimOff {
    if ($script:Headless) { return [bool]$script:FakeAnimOff }
    if (([DateTime]::UtcNow - $script:MotionAt).TotalSeconds -ge 30) { $script:MotionAt = [DateTime]::UtcNow; $script:WindowsAnimOff = -not [SubNative]::AnimationsOn() }
    $script:WindowsAnimOff
}
function Test-ReducedMotion {
    switch ([string]$script:S.ReducedMotion) { 'on' { return $true } 'off' { return $false } default { return (Test-WindowsAnimOff) } }
}
function Get-SlidePx { if (Test-ReducedMotion) { 0 } else { Px 40 } }

# ---------------------------------------------------------------- stats
function Read-Stats {
    $h = @{}
    $r = Read-JsonFile $StatsPath -Daily
    Add-FileNote $r 'Your break history is safe' "Your break history couldn't be read" 'The file got damaged and there was no copy to go back to, so counting starts again today. The damaged file is kept as stats.damaged.json.'
    if (-not $r.Data) { return $h }
    foreach ($p in $r.Data.PSObject.Properties) {
        try {                                                      # (one day that makes no sense doesn't lose the others)
            # Moved (minutes spent on breaks) is only known for days since it started being counted; $null before that.
            # (A saved null must stay null: [double]$null would quietly turn "unknown" into 0.)
            $mv = $(if ($null -ne $p.Value.Moved) { [double]$p.Value.Moved } else { $null })
            # Breaks done but 0 minutes can't happen once minutes are counted (every finished break adds its
            # minutes): it's a day from before counting began that an earlier version saved as 0. Back to unknown.
            if ($mv -eq 0 -and [int]$p.Value.Done -gt 0) { $mv = $null }
            $sh = [int[]]::new(24)
            if ($p.Value.SnoozeHours) { $i = 0; foreach ($x in @($p.Value.SnoozeHours)) { if ($i -lt 24) { $sh[$i] = [int]$x }; $i++ } }
            $h[$p.Name] = @{ Done = [int]$p.Value.Done; Skipped = [int]$p.Value.Skipped; Snoozed = [int]$p.Value.Snoozed; Moved = $mv
                Sat = [double]$p.Value.Sat; Longest = [double]$p.Value.Longest; SnoozeHours = $sh; Water = [int]$p.Value.Water; Eye = [int]$p.Value.Eye; Wrapped = [int]$p.Value.Wrapped }
        } catch { Write-Log "stats, $($p.Name): $_" }
    }
    $h
}
function Get-StatDay([string]$d) {
    # a new day is counted from its start, so its minutes begin at 0; an older day keeps "unknown" (null)
    # until a break actually finishes (Add-MovedMinutes) - a snooze or skip doesn't make the minutes known
    if (-not $script:Stats.ContainsKey($d)) { $script:Stats[$d] = New-StatDay }
    $day = $script:Stats[$d]
    foreach ($k in 'Sat', 'Longest', 'Water', 'Eye', 'Wrapped') { if (-not $day.ContainsKey($k)) { $day[$k] = 0 } }   # days saved by older versions
    if (-not $day.SnoozeHours) { $day.SnoozeHours = [int[]]::new(24) }
    $day
}
# Per day: breaks done / skipped / snoozed, minutes on breaks (Moved), minutes sitting (Sat), the longest unbroken
# sitting stretch in minutes (Longest), snoozes per hour of the day (SnoozeHours), glasses of water, eye breaks.
function New-StatDay { @{ Done = 0; Skipped = 0; Snoozed = 0; Moved = 0.0; Sat = 0.0; Longest = 0.0; SnoozeHours = [int[]]::new(24); Water = 0; Eye = 0; Wrapped = 0 } }
$script:StatsSavedAt = [DateTime]::MinValue
function Save-Stats { $script:StatsSavedAt = [DateTime]::UtcNow; try { Save-JsonFile $StatsPath $script:Stats -Daily -Compact } catch { Write-Log "stats write: $_" } }
function Add-Stat([string]$Field) {
    $day = Get-StatDay ((Get-Date).ToString('yyyy-MM-dd'))
    $day[$Field] = [int]$day[$Field] + 1
    if ($Field -eq 'Snoozed') { $day.SnoozeHours[(Get-Date).Hour]++ }   # when in the day you snooze
    Save-Stats
}
# Sitting time, from the timer: $seconds just sat, $stretch = the current unbroken stretch so far (seconds).
# Saved every 5 minutes (not every second), and whenever anything else is saved.
function Add-SittingTime([double]$seconds, [double]$stretch) {
    $day = Get-StatDay ((Get-Date).ToString('yyyy-MM-dd'))
    $day.Sat = [double]$day.Sat + $seconds / 60          # (not rounded: a second at a time, that adds up to 20 % too much)
    if ($stretch / 60 -gt [double]$day.Longest) { $day.Longest = [Math]::Round($stretch / 60, 1) }
    if (([DateTime]::UtcNow - $script:StatsSavedAt).TotalMinutes -ge 5 -and -not $script:Headless) { Save-Stats }
}
# A glass of water drunk (from the break screen or the tray menu); returns today's count.
function Add-Water { Add-Stat 'Water'; [int](Get-TodayStats).Water }
function Format-Glasses([int]$n) { '{0} glass{1}' -f $n, $(if ($n -eq 1) { '' } else { 'es' }) }
function Add-MovedMinutes([double]$minutes) {
    $day = Get-StatDay ((Get-Date).ToString('yyyy-MM-dd'))
    $day.Moved = [Math]::Round([double]$day.Moved + $minutes, 1)   # an unknown (null) day starts counting here, from 0
}                                                                    # (saved with the finished break itself: see Complete-Break)
function Get-TodayStats {
    $d = (Get-Date).ToString('yyyy-MM-dd')
    if ($script:Stats.ContainsKey($d)) { Get-StatDay $d } else { New-StatDay }
}
function Get-DayDone([datetime]$day) {
    $k = $day.ToString('yyyy-MM-dd')
    if ($script:Stats.ContainsKey($k)) { [int]$script:Stats[$k].Done } else { 0 }
}
# Days in a row with a break. A day off (the PC hardly used) is skipped rather than ending it, up to a week of them.
function Test-DayOff([datetime]$day) {
    $s = $script:Stats[$day.ToString('yyyy-MM-dd')]
    -not $s -or ([int]$s.Done + [int]$s.Skipped + [int]$s.Snoozed -eq 0 -and [double]$s.Sat -lt 30)
}
function Get-Streak {
    $n = 0; $off = 0; $day = (Get-Date).Date
    if ((Get-DayDone $day) -eq 0) { $day = $day.AddDays(-1) }   # today isn't over yet
    while ($off -le 7) {
        if ((Get-DayDone $day) -gt 0) { $n++; $off = 0 } elseif (Test-DayOff $day) { $off++ } else { break }
        $day = $day.AddDays(-1)
    }
    $n
}
# The last 7 days (oldest first, today last) and the 7 before them, for the "Your week" window.
function Get-WeekSummary([datetime]$today = (Get-Date).Date) {
    $days = foreach ($i in 6..0) {
        $d = $today.AddDays(-$i); $k = $d.ToString('yyyy-MM-dd')
        $s = $(if ($script:Stats.ContainsKey($k)) { $script:Stats[$k] } else { $null })
        [pscustomobject]@{ Date = $d; Done = [int]$(if ($s) { $s.Done } else { 0 }); Skipped = [int]$(if ($s) { $s.Skipped } else { 0 })
            Snoozed = [int]$(if ($s) { $s.Snoozed } else { 0 }); Moved = $(if ($s) { $s.Moved } else { 0.0 })
            Sat = [double]$(if ($s) { $s.Sat } else { 0 }); Longest = [double]$(if ($s) { $s.Longest } else { 0 })
            Water = [int]$(if ($s) { $s.Water } else { 0 }); Eye = [int]$(if ($s) { $s.Eye } else { 0 })
            SnoozeHours = $(if ($s -and $s.SnoozeHours) { @($s.SnoozeHours) } else { @(0) * 24 }) }
    }
    $prev = 0; foreach ($i in 13..7) { $prev += Get-DayDone $today.AddDays(-$i) }
    $best = $days | Sort-Object Done, Date -Descending | Select-Object -First 1
    [pscustomobject]@{
        Days = @($days); Done = [int]($days | Measure-Object Done -Sum).Sum; Skipped = [int]($days | Measure-Object Skipped -Sum).Sum
        Snoozed = [int]($days | Measure-Object Snoozed -Sum).Sum
        Moved = [double](@($days | Where-Object { $null -ne $_.Moved }) | Measure-Object Moved -Sum).Sum
        MovedPartial = [bool]@($days | Where-Object { $null -eq $_.Moved -and $_.Done -gt 0 }).Count   # some days are from before minutes were counted
        PrevDone = $prev; Best = $(if ($best.Done -gt 0) { $best } else { $null }); Streak = Get-Streak
        Today = $days[6]; Water = [int]($days | Measure-Object Water -Sum).Sum; SnoozePeak = Get-SnoozePeak $days
    }
}
# The hour you snooze most this week (at least 3 snoozes in it, and more than any other hour), or -1.
function Get-SnoozePeak($days) {
    $h = [int[]]::new(24)
    foreach ($d in $days) { for ($i = 0; $i -lt 24; $i++) { if ($i -lt @($d.SnoozeHours).Count) { $h[$i] += [int]$d.SnoozeHours[$i] } } }
    $best = -1; $n = 2
    for ($i = 0; $i -lt 24; $i++) { if ($h[$i] -gt $n) { $best = $i; $n = $h[$i] } elseif ($h[$i] -eq $n -and $best -ge 0) { $best = -2 } }
    $(if ($best -ge 0) { $best } else { -1 })
}
function Format-Hour([int]$h) { ([datetime]::Today.AddHours($h)).ToString('h tt').ToLower() }
# One plain suggestion for today, from what's happened so far.
function Get-Insight($w) {
    $goal = [Math]::Max(1, [int]$script:S.DailyGoal); $t = $w.Today
    if ($t.Longest -ge 90) { return 'Your longest stretch sitting today was {0}. When the heads-up comes, try standing instead of snoozing.' -f (Format-Minutes $t.Longest) }
    if ($w.SnoozePeak -ge 0) { return 'You snooze most around {0}. That is often when a break helps most - give it a go next time.' -f (Format-Hour $w.SnoozePeak) }
    if ($t.Done -ge $goal) { return "Today's goal reached. Nice work - anything more is a bonus." }
    if ($t.Done -eq 0 -and $t.Sat -lt 30) { return 'A fresh start. Your first break is on its way.' }
    $left = $goal - $t.Done
    '{0} more break{1} to reach today''s goal.' -f $left, $(if ($left -eq 1) { '' } else { 's' })
}
