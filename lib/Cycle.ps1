# Tinop - Cycle.ps1
# Small helpers, being busy (calls, full screen), the sitting/break timer, and turning Tinop off for a while.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- helpers
function Get-IdleSeconds { if ($script:Headless) { [double]$script:FakeIdle } else { [SubNative]::IdleSeconds() } }

# ---- busy: on a call, presenting, or in a full-screen app. Breaks (and their heads-up) wait until you're done.
# Returns 'call:<app>', 'present', 'fullscreen' or ''. Checked at most every 4 seconds.
$script:BusyAt = [DateTime]::MinValue
$script:BusyLast = ''
$script:FakeBusy = ''
$script:HeldFor = ''
function Get-BusyReason {
    if ($script:Headless) { return [string]$script:FakeBusy }
    if (([DateTime]::UtcNow - $script:BusyAt).TotalSeconds -lt 4) { return $script:BusyLast }
    $script:BusyAt = [DateTime]::UtcNow
    $r = ''
    try {
        $who = [SubNative]::MicOrCamUser()
        if ($who) { $r = 'call:' + $who }
        else {
            $st = [SubNative]::NotificationState()
            if ($st -eq 4) { $r = 'present' } elseif ($st -eq 2 -or $st -eq 3) { $r = 'fullscreen' }
        }
    } catch { Write-Log "busy check: $_" }
    $script:BusyLast = $r
    $r
}
function Format-BusyReason([string]$r) {
    if ($r -like 'call:*') {
        $app = $r.Substring(5)
        $nice = @{ chrome = 'Chrome'; msedge = 'Edge'; firefox = 'Firefox'; Teams = 'Teams'; MSTeams = 'Teams'; ms = 'Teams'; Zoom = 'Zoom'; slack = 'Slack'; Discord = 'Discord'; WhatsApp = 'WhatsApp'; '5319275A.WhatsAppDesktop' = 'WhatsApp'; Skype = 'Skype'; 'Adobe Audition' = 'Audition'
            Resolve = 'DaVinci Resolve'; CamtasiaRecorder = 'Camtasia'; Letsview = 'LetsView'; obs64 = 'OBS'; 'Microsoft.WindowsSoundRecorder' = 'Sound Recorder'; 'Microsoft.WindowsCamera' = 'Camera' }
        if ($nice.ContainsKey($app)) { $app = $nice[$app] }
        return "your mic or camera is in use ($app)"
    }
    if ($r -like 'meeting:*') { $t = $r.Substring(8); if ($t.Length -gt 30) { $t = $t.Substring(0, 29) + '...' }; return "you're in a meeting ($t)" }
    switch ($r) { 'present' { return "you're presenting" } 'fullscreen' { return 'a full-screen app is open' } }
    ''
}
# Windows' Do not disturb is on (and Tinop is set to respect it): no tips or small notes, and no sounds.
# Stand-up breaks still come, quietly. Checked at most every 5 seconds.
$script:DndAt = [DateTime]::MinValue; $script:DndLast = $false; $script:FakeDnd = $false
function Test-QuietNow {
    if (-not $script:S.RespectDnd) { return $false }
    if ($script:Headless) { return [bool]$script:FakeDnd }
    if (([DateTime]::UtcNow - $script:DndAt).TotalSeconds -ge 5) {
        $script:DndAt = [DateTime]::UtcNow
        try { $script:DndLast = [SubNative]::DoNotDisturb() } catch { $script:DndLast = $false }
    }
    $script:DndLast
}
# What holds a break back right now, if Tinop is set to wait for it: a call, presenting, a full-screen app (see
# Get-BusyReason) or a meeting in your calendar ('meeting:<title>'). '' when you're free.
function Get-HoldReason {
    if (-not $script:S.HoldWhenBusy) { return '' }
    $busy = Get-BusyReason
    if (-not $busy) { $m = Get-CurrentMeeting; if ($m) { $busy = 'meeting:' + $m.Title } }
    $busy
}
# The small notes that come by themselves, and their sounds, wait for the same things, and for Do not disturb.
function Test-NoteWaits { (Test-QuietNow) -or [bool](Get-HoldReason) }
function Get-Remaining { [Math]::Max(0.0, $script:TargetSeconds - $script:SatSeconds) }
function Format-Clock([double]$sec) {
    $s = [int][Math]::Ceiling([Math]::Max(0, $sec))
    '{0}:{1:00}' -f [int][Math]::Floor($s / 60), ($s % 60)
}
function Test-ActiveHours {
    if (-not $script:S.ActiveHoursOn) { return $true }
    $a = [TimeSpan]::Zero; $b = [TimeSpan]::Zero
    if (-not [TimeSpan]::TryParse([string]$script:S.ActiveStart, [ref]$a)) { return $true }
    if (-not [TimeSpan]::TryParse([string]$script:S.ActiveEnd, [ref]$b)) { return $true }
    $t = (Get-Date).TimeOfDay
    if ($a -le $b) { return ($t -ge $a -and $t -lt $b) }
    return ($t -ge $a -or $t -lt $b)   # e.g. 20:00 to 02:00
}
function New-Label([string]$text, $font, $color, [int]$maxW = 0) {
    $l = [System.Windows.Forms.Label]::new()
    $l.UseMnemonic = $false
    $l.Text = $text; $l.Font = $font; $l.ForeColor = $color
    $l.AutoSize = $true; $l.BackColor = [System.Drawing.Color]::Transparent
    $l.TextAlign = 'MiddleCenter'; $l.Anchor = 'None'
    if ($maxW -gt 0) { $l.MaximumSize = [System.Drawing.Size]::new($maxW, 0) }
    $l
}
function New-FlatButton([string]$text, $back, $fore, [double]$size = 11) {
    $b = [System.Windows.Forms.Button]::new()
    $b.Text = $text; $b.Font = Fnt $size 'Bold'
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $back; $b.ForeColor = $fore
    # hover brightens, press darkens
    $b.FlatAppearance.MouseOverBackColor = Mix-Color $back ([System.Drawing.Color]::White) 0.12
    $b.FlatAppearance.MouseDownBackColor = Mix-Color $back ([System.Drawing.Color]::Black) 0.18
    $b.AutoSize = $true; $b.AutoSizeMode = 'GrowAndShrink'
    $b.Padding = [System.Windows.Forms.Padding]::new((Px 14), (Px 6), (Px 14), (Px 6))
    $b.Margin = [System.Windows.Forms.Padding]::new((Px 6))
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.UseMnemonic = $false
    $b.add_MouseDown({ try { Play-Pop } catch {} })
    $b
}
function Get-SnoozeText {
    $left = [int]$script:S.MaxSnoozes - $script:SnoozesUsed
    if ($left -le 0) { return 'No snoozes left' }
    'Snooze {0} min ({1} left)' -f $script:S.SnoozeMinutes, $left
}

# ---------------------------------------------------------------- cycle
# Sitting sessions since the last real rest. Every few of them, the break is a longer one.
# A longer break done, or being away/turned off for at least that long, starts the count again.
$script:SessionsSinceLong = 0
$script:BreakIsLong = $false
function Test-LongBreakDue {
    [bool]$script:S.LongBreakOn -and ($script:SessionsSinceLong + 1) -ge [Math]::Max(2, [int]$script:S.LongBreakEvery)
}
function Register-Rest([double]$seconds) {
    if ($seconds -ge [double]$script:S.LongBreakMinutes * 60) { $script:SessionsSinceLong = 0 }
}
function Reset-Cycle {
    $script:SatSeconds = 0.0
    $script:TargetSeconds = [double]$script:S.IntervalMinutes * 60
    $script:SnoozesUsed = 0
    $script:TipShown = $false
    $script:HeldFor = ''
    $script:BackOnDue = $false                                        # "Tinop is back on" still has to be said
    $script:PulledMeeting = $null
    $script:NaturalTaken = $false; $script:LastFg = $null
    $script:EyeSat = 0.0                                              # a stand-up break rests your eyes too
    if ($script:Phase -eq 'Warning') { Hide-Warning }
    if ($script:Phase -ne 'Break') { $script:Phase = 'Sitting' }
}

# ---------------------------------------------------------------- end of the day
# Once a day: after this many hours sitting at the PC, a nudge to wrap up with a summary of the day;
# or, with "only remind me between" set, the summary when those hours end. (Wrapped = shown today.)
function Get-DaySummary {
    $td = Get-TodayStats
    $s = '{0} break{1} done' -f $td.Done, $(if ($td.Done -eq 1) { '' } else { 's' })
    if ($td.Longest -ge 1) { $s += ', longest stretch sitting {0}' -f (Format-Duration $td.Longest) }
    if ($td.Water -gt 0) { $s += ', ' + (Format-Glasses $td.Water) + ' of water' }
    $s + '.'
}
function Test-EndOfDay([switch]$HoursOver) {
    if (-not $script:S.EndOfDayOn) { return }
    $day = Get-StatDay ((Get-Date).ToString('yyyy-MM-dd'))
    if ([int]$day.Wrapped -gt 0) { return }
    if ($HoursOver) {
        if ($day.Sat -lt 30) { return }                               # barely used the PC today: nothing to sum up
        $title = 'That''s it for today'; $lead = 'Your reminders are done for the day. '
    } elseif ($day.Sat -ge [double]$script:S.EndOfDayHours * 60) {
        $title = 'That''s {0} at your desk today' -f (Format-Duration $day.Sat); $lead = 'Time to wrap up? '
    } else { return }
    if (Test-NoteWaits) { return }                                    # it comes after your call, or Do not disturb
    $day.Wrapped = 1; Save-Stats
    Show-Toast $title ($lead + 'Today: ' + (Get-DaySummary)) 15
    Play-Soft
}

# ---------------------------------------------------------------- standing desk
# Sit for a while, stand for a while: a note when it's time to switch. Time standing isn't counted as sitting.
# The note waits if a stand-up break is close or you're busy; the tray menu can correct which one you're doing.
$script:Posture = 'sit'; $script:PostureSec = 0.0
function Set-Posture([string]$p) { $script:Posture = $p; $script:PostureSec = 0.0; Update-Tray -Menu }
function Update-Posture([double]$sec, [double]$rem) {
    if (-not $script:S.StandingDeskOn) { return }
    $script:PostureSec += $sec
    $limit = [double]$(if ($script:Posture -eq 'stand') { $script:S.DeskStandMinutes } else { $script:S.DeskSitMinutes }) * 60
    if ($script:PostureSec -lt $limit -or $script:Phase -ne 'Sitting' -or $rem -le [double]$script:S.WarnSeconds + 90) { return }
    if ((Get-BusyReason) -or (Test-QuietNow)) { return }
    if ($script:Posture -eq 'stand') {
        Set-Posture 'sit'
        Show-Toast 'Time to sit for a while' ('You''ve stood for {0} min. Lower the desk and sit comfortably.' -f $script:S.DeskStandMinutes) 10
    } else {
        Set-Posture 'stand'
        Show-Toast 'Time to stand' ('Raise your desk and work standing for {0} min.' -f $script:S.DeskStandMinutes) 10
    }
    Play-Soft
}

# Moments Tinop remembers: "last looked at", "close this at". When the PC's clock is put back they all lie ahead, and
# everything would wait until the clock has caught up again. So they are put back with it.
$script:Moments = @('BusyAt', 'DndAt', 'MotionAt', 'WatchingAt', 'ThereAt', 'MediaWatchAt', 'MediaActAt', 'MusicLateUntil', 'YtMusicAppAt', 'StatsSavedAt', 'CalExpandedAt', 'CalFetchedAt', 'ErrorToldAt', 'TinopStartedAt',
    'ToastShownAt', 'ToastHideAt', 'WarnSlideStart', 'BreakShownAt', 'BreakDoneAt', 'BreakFadeOutAt', 'EyeEndAt')
function Move-Moments([double]$sec) {
    foreach ($n in $script:Moments) {
        $v = (Get-Variable -Name $n -Scope Script -ErrorAction SilentlyContinue).Value
        if ($v -is [DateTime] -and $v.Year -gt 2000) { Set-Variable -Name $n -Scope Script -Value $v.AddSeconds($sec) }
    }
}

function Invoke-Tick {
    $now = [DateTime]::UtcNow
    $delta = ($now - $script:LastTick).TotalSeconds
    $script:LastTick = $now
    if ($delta -lt 0) { Move-Moments ($delta - 1); $delta = 1 }     # the clock was put back: carry on as if it hadn't been

    Close-StuckWindows
    if ($script:S.FocusMusicOn -or $now -lt $script:MusicLateUntil) { try { Watch-Music } catch {} }   # notices when you pause your music yourself
    if ($script:Phase -eq 'Break') { Update-Break $delta; Update-Tray; return }
    if ($delta -gt 120) { Register-Rest $delta; $script:MusicArmed = $true; Reset-Cycle; Update-Tray; return }   # PC was asleep - you were away

    if ($script:PausedUntil) {
        $left = ($script:PausedUntil - (Get-Date)).TotalSeconds
        if ($left -gt 0) {
            if (-not $script:PauseWarned -and $left -le 60 -and $left -gt 20 -and -not (Get-HoldReason)) {      # (not during a call: "back on" comes after it)
                $script:PauseWarned = $true
                Show-Toast 'Tinop turns back on in 1 minute' ('The time you set ({0}) is almost here.' -f $script:PausedUntil.ToString('t')) -ByItself
                Play-Soft
            }
            $script:MusicArmed = $true
            Update-Tray; return
        }
        $script:PausedUntil = $null
        Save-State
        $script:SessionsSinceLong = 0
        Reset-Cycle
        $script:BackOnDue = $true
    }
    if ($script:BackOnDue -and -not (Get-HoldReason)) {                 # said at once, or after your call
        $script:BackOnDue = $false
        if (-not $script:HeldFor) {                                     # (a break that waited too says enough: its heads-up is next)
            Show-Toast 'Tinop is back on' ('Next stand-up in {0} min.' -f [int][Math]::Ceiling((Get-Remaining) / 60)) -ByItself
            Play-Sfx 'backon'
        }
    }
    if (-not (Test-ActiveHours)) {
        if ($script:SatSeconds -gt 0) { Reset-Cycle; $script:HoursEnded = $true }                        # your hours just ended: the day's summary,
        if ($script:HoursEnded -and -not (Test-NoteWaits)) { $script:HoursEnded = $false; Test-EndOfDay -HoursOver }     # once you may be disturbed
        $script:SessionsSinceLong = 0
        $script:MusicArmed = $true
        Update-Tray; return
    }
    $script:HoursEnded = $false
    # Away from the keyboard long enough? That counts as a break - start fresh. In a call or watching something you're
    # still sitting there, even without touching the keyboard: then the time away counts from when that ended.
    $idle = Get-IdleSeconds
    if ($idle -ge 60 -and ((Get-BusyReason) -or (Test-Watching $idle))) { $script:ThereAt = $now }
    $away = [Math]::Min($idle, ($now - $script:ThereAt).TotalSeconds)
    if ($away -ge [double]$script:S.IdleResetMinutes * 60) {
        Register-Rest $away
        $script:MusicArmed = $true
        if ($script:SatSeconds -gt 0 -or $script:Phase -eq 'Warning') { Reset-Cycle }
        Update-Tray; return
    }
    # at the PC after Tinop started, turned back on, or you were away: a focus session begins
    if ($script:MusicArmed) { $script:MusicArmed = $false; Request-FocusMusic 'start' }

    $script:SatSeconds += [Math]::Min($delta, 5)
    if (-not ($script:S.StandingDeskOn -and $script:Posture -eq 'stand')) {
        Add-SittingTime ([Math]::Min($delta, 5)) $script:SatSeconds    # today's sitting time and longest stretch (not while standing)
    }
    Test-EndOfDay                                                   # been at it long enough today? a nudge to wrap up
    $rem = Get-Remaining
    # Your calendar: a meeting soon, and the break would land in it? Take it now instead, before the meeting
    # (once you've sat at least half your interval, and only if the break can finish before the meeting starts).
    if ((Test-CalendarOn) -and $script:Phase -eq 'Sitting') {
        $next = Get-NextMeeting
        if ($next -and $next.Key -ne $script:PulledFor) {
            $until = ($next.Start - (Get-Date)).TotalSeconds
            $warn = [Math]::Max([double]$script:S.WarnSeconds, 0)
            $len = [double]$(if (Test-LongBreakDue) { $script:S.LongBreakMinutes } else { $script:S.BreakMinutes }) * 60
            if ($until -le [double]$script:S.CalendarLead * 60 -and $until -gt $warn + $len -and $rem -gt $until - $len - $warn -and $script:SatSeconds -ge $script:TargetSeconds / 2) {
                $script:PulledFor = $next.Key; $script:PulledMeeting = $next
                $script:TargetSeconds = $script:SatSeconds + [Math]::Max($warn, 1)
                $rem = Get-Remaining
            }
        }
    }
    # A natural pause: in the last few minutes before a break, stopping typing for a moment or switching to
    # another app is a good stopping point, so the heads-up starts then (up to 3 minutes early) instead of
    # interrupting you mid-sentence. Never during a call or a meeting. No pause: the break comes on time.
    if ($script:S.NaturalPause -and $script:Phase -eq 'Sitting' -and -not $script:NaturalTaken -and [int]$script:S.WarnSeconds -gt 0) {
        $warn = [Math]::Max([double]$script:S.WarnSeconds, 0)
        if ($rem -le $warn + 180 -and $rem -gt $warn + 5) {
            $fg = $(if ($script:Headless) { $script:FakeFg } else { [string][SubNative]::GetForegroundWindow() })
            $paused = $idle -ge 20                                                          # (being away long enough was handled above)
            $switched = $script:LastFg -and $fg -ne $script:LastFg
            $script:LastFg = $fg
            if (($paused -or $switched) -and -not (Get-BusyReason) -and -not (Get-CurrentMeeting)) {
                $script:NaturalTaken = $true
                $script:TargetSeconds = $script:SatSeconds + [Math]::Max($warn, 1)
                $rem = Get-Remaining
            }
        } else { $script:LastFg = $null }
    }
    Update-Posture ([Math]::Min($delta, 5)) $rem                     # standing desk: time to switch?
    # On a call, presenting or full screen when a break is near? Hold it (and its heads-up) until you're done.
    # The break stays just out of reach, so once you're free the heads-up counts down in full before it starts.
    $lead = [Math]::Max([double]$script:S.WarnSeconds, 30)
    if ($rem -le $lead + 2) {
        $busy = Get-HoldReason
        if ($busy) {
            $script:HeldFor = $busy
            if ($script:Phase -eq 'Warning') { Hide-Warning; $script:Phase = 'Sitting' }
            $script:TargetSeconds = $script:SatSeconds + $lead + 1
            Update-Tray; return
        }
    }
    $script:HeldFor = ''
    # eyes: every 20 minutes (or as set), 20 seconds looking far away - not near a stand-up break, not when busy
    if ($script:S.EyeBreaksOn) {
        $script:EyeSat += [Math]::Min($delta, 5)
        if ($script:EyeEndAt -and $now -ge $script:EyeEndAt) { $script:EyeEndAt = $null; Play-Soft }   # 20 seconds up: a soft sound, back to it
        if ($script:EyeSat -ge [double]$script:S.EyeMinutes * 60 -and $script:Phase -eq 'Sitting' -and $rem -gt [double]$script:S.WarnSeconds + 120) {
            $script:EyeSat = 0.0
            if (-not (Get-BusyReason) -and -not (Get-CurrentMeeting) -and -not (Test-QuietNow)) {
                Add-Stat 'Eye'
                Show-Toast 'Rest your eyes' 'Look at something far away - about 6 metres (20 feet) - for 20 seconds. I''ll chime when it''s time.' 20
                Play-Soft
                $script:EyeEndAt = $now.AddSeconds(20)
            }
        }
    }
    # halfway between breaks, a gentle health tip (unless it would land right before the heads-up, or you're busy)
    if ($script:S.TipsOn -and -not $script:TipShown -and -not (Test-QuietNow) -and $script:SatSeconds -ge $script:TargetSeconds / 2 -and $rem -gt [double]$script:S.WarnSeconds + 60 -and
        -not ($script:S.HoldWhenBusy -and (Get-BusyReason))) {
        $script:TipShown = $true
        Show-Toast 'Health tip' (Get-NextTip) 10
    }
    if ($rem -le 0) { Start-Break; Update-Tray; return }
    if ($script:Phase -eq 'Sitting' -and [int]$script:S.WarnSeconds -gt 0 -and $rem -le [double]$script:S.WarnSeconds + 0.01) { Show-Warning }   # (+0.01: seconds are decimals, and adding then taking away can leave a hair over)
    if ($script:Phase -eq 'Warning') { Update-Warning }
    Update-Tray
}

function Invoke-Snooze {
    if ($script:SnoozesUsed -ge [int]$script:S.MaxSnoozes) { return }
    $script:SnoozesUsed++
    Add-Stat 'Snoozed'
    $script:TargetSeconds = $script:SatSeconds + [double]$script:S.SnoozeMinutes * 60
    if ($script:Phase -eq 'Break') { Close-BreakForms -Animate } else { Hide-Warning }
    $script:Phase = 'Sitting'
    Update-Tray
}

# ---------------------------------------------------------------- turning Tinop off for a while
function Format-When([datetime]$d) {
    $today = (Get-Date).Date
    if ($d.Date -eq $today) { return $d.ToString('t') }
    if ($d.Date -eq $today.AddDays(1)) { return 'tomorrow at ' + $d.ToString('t') }
    $d.ToString('dddd') + ' at ' + $d.ToString('t')
}
function Format-Span([timespan]$t) {
    $mins = [int][Math]::Ceiling($t.TotalMinutes)
    if ($mins -lt 60) { return "$mins min" }
    $h = [int][Math]::Floor($mins / 60); $m = $mins % 60
    if ($m -eq 0) { "$h h" } else { "$h h $m min" }
}
function Get-TomorrowMorning {
    $start = [TimeSpan]::FromHours(8)
    $x = [TimeSpan]::Zero
    if ([TimeSpan]::TryParse([string]$script:S.ActiveStart, [ref]$x)) { $start = $x }
    $day = (Get-Date).Date
    if ((Get-Date).TimeOfDay -ge $start) { $day = $day.AddDays(1) }
    $day.Add($start)
}
function Save-State {
    try {
        Save-JsonFile $StatePath @{ PausedUntil = $(if ($script:PausedUntil) { $script:PausedUntil.ToString('o') } else { $null }); HeadsUpSpot = $script:WarnSpot; KeysTold = $script:KeysTold }
    } catch { Write-Log "state write: $_" }
}
function Read-State {
    try {
        $r = Read-JsonFile $StatePath; $j = $r.Data
        if ($j.PausedUntil -and -not $r.Copy) {                           # (an older copy may be from before you turned Tinop back on)
            $d = [datetime]::Parse($j.PausedUntil, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToLocalTime()
            if ($d -gt (Get-Date)) { $script:PausedUntil = $d; $script:PauseWarned = ($d - (Get-Date)).TotalSeconds -le 60 }
        }
        $script:KeysTold = [string]$j.KeysTold
        $hs = $j.HeadsUpSpot                                              # where you last dragged the heads-up
        if ($hs -and $hs.H -in 'L', 'R' -and $hs.V -in 'T', 'B') { $script:WarnSpot = @{ H = [string]$hs.H; X = [int]$hs.X; V = [string]$hs.V; Y = [int]$hs.Y } }
    } catch { Write-Log "state read: $_" }
}
# The note when Tinop starts: that it's on (or off until when) - and first, anything you should know about your files.
function Get-StartNote {
    if ($script:FileNotes.Count) {
        $n = @($script:FileNotes)
        $more = $(if ($n.Count -gt 1) { ' ' + $n[1].Title + '. ' + $n[1].Text } else { '' })
        $next = $(if ($script:PausedUntil) { 'Tinop is off until ' + (Format-When $script:PausedUntil) + '.' } else { 'Next stand-up in {0} min.' -f $script:S.IntervalMinutes })
        return @{ Title = $n[0].Title; Text = $n[0].Text + $more + ' ' + $next; Seconds = 20 }
    }
    if ($script:Restarted) { return @{ Title = 'Tinop had a problem and started again'; Text = 'Next stand-up in {0} min. What went wrong is written down in error.log.' -f $script:S.IntervalMinutes; Seconds = 10; ByItself = $true } }
    $auto = Test-StartedWithWindows                       # (you didn't start it yourself just now)
    if ($script:PausedUntil) { return @{ Title = 'Tinop is off until ' + (Format-When $script:PausedUntil); Text = 'It will turn back on by itself. Right-click the icon near the clock to turn it on sooner.'; Seconds = 7; ByItself = $auto } }
    $news = $(if ($auto -and (Test-QuietNow)) { '' } else { Get-HotKeyNews })                    # (not in a note that won't be shown)
    @{ Title = 'Tinop is on'; Text = ('I will remind you to stand every {0} min. Right-click the icon near the clock for options.' -f $script:S.IntervalMinutes) + $news; Seconds = $(if ($news) { 15 } else { 7 }); ByItself = $auto }
}
function Set-PauseUntil([datetime]$until) {
    if ($script:Phase -eq 'Break') { return }
    if ($until -le (Get-Date)) { return }
    Hide-Warning
    $script:Phase = 'Sitting'
    $script:PausedUntil = $until
    $script:PauseWarned = ($until - (Get-Date)).TotalSeconds -le 60
    Save-State
    Update-Tray
    Show-Toast ('Tinop is off until ' + (Format-When $until)) ("That's {0} from now. I'll let you know a minute before it turns back on." -f (Format-Span ($until - (Get-Date))))
    Play-Pop
}
function Set-Pause([int]$minutes) { Set-PauseUntil ((Get-Date).AddMinutes($minutes)) }
function Clear-Pause {
    $script:PausedUntil = $null
    Save-State
    Reset-Cycle
    Update-Tray
    Show-Toast 'Tinop is back on' ('Next stand-up in {0} min.' -f $script:S.IntervalMinutes)
    Play-Sfx 'backon' 0.8
}

# A small dialog for "turn off until a time I choose".
function Show-PauseDialog {
    if ($script:SettingsOpen) { return }
    $f = [System.Windows.Forms.Form]::new()
    $f.Text = 'Turn Tinop off'
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'; $f.ShowInTaskbar = $false
    if ($script:IconGreen) { $f.Icon = $script:IconGreen }
    $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'; $f.Font = Fnt 10
    $f.add_Shown({ param($s, $e) $s.Activate() })                 # in front, but not always on top
    $f.Padding = [System.Windows.Forms.Padding]::new((Px 18))

    $t = [System.Windows.Forms.TableLayoutPanel]::new()
    $t.AutoSize = $true; $t.AutoSizeMode = 'GrowAndShrink'; $t.ColumnCount = 1; $t.Dock = 'Fill'
    $head = [System.Windows.Forms.Label]::new(); $head.Text = 'Turn reminders off until'; $head.Font = Fnt 13 'Bold'; $head.AutoSize = $true

    $pick = [System.Windows.Forms.DateTimePicker]::new()
    # times as your Windows clock shows them (9:30 PM or 21:30)
    $pick.Format = 'Custom'; $pick.CustomFormat = [Globalization.CultureInfo]::CurrentCulture.DateTimeFormat.ShortTimePattern; $pick.ShowUpDown = $true
    $pick.AccessibleName = 'Turn reminders off until'
    $pick.Font = Fnt 16; $pick.Width = Px 150
    $pick.Margin = [System.Windows.Forms.Padding]::new(0, (Px 10), 0, (Px 6))
    $start = (Get-Date).AddHours(1)
    $start = $start.Date.AddMinutes([Math]::Ceiling($start.TimeOfDay.TotalMinutes / 15) * 15)
    $pick.Value = $start

    $quick = [System.Windows.Forms.FlowLayoutPanel]::new(); $quick.AutoSize = $true; $quick.WrapContents = $true
    $quick.MaximumSize = [System.Drawing.Size]::new((Px 420), 0)
    foreach ($q in @(@('30 min', 30), @('1 hour', 60), @('2 hours', 120), @('4 hours', 240), @('Tomorrow morning', -1))) {
        $b = [System.Windows.Forms.Button]::new(); $b.Text = $q[0]; $b.Tag = $q[1]; $b.AutoSize = $true
        $b.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 6), (Px 6))
        $b.add_Click({
            param($s, $e)
            $m = [int]$s.Tag
            $script:PausePick.Value = $(if ($m -lt 0) { Get-TomorrowMorning } else { (Get-Date).AddMinutes($m) })
        })
        $quick.Controls.Add($b)
    }
    $info = [System.Windows.Forms.Label]::new(); $info.AutoSize = $true
    $info.ForeColor = Get-HintColor                                # (Windows' text colour when high contrast is on)
    $info.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), 0, 0)

    $btns = [System.Windows.Forms.FlowLayoutPanel]::new(); $btns.AutoSize = $true; $btns.FlowDirection = 'RightToLeft'; $btns.Dock = 'Fill'
    $btns.Margin = [System.Windows.Forms.Padding]::new(0, (Px 14), 0, 0)
    $ok = [System.Windows.Forms.Button]::new(); $ok.Text = 'Turn off'; $ok.AutoSize = $true; $ok.DialogResult = 'OK'; $ok.Tag = 'primary'
    $cancel = [System.Windows.Forms.Button]::new(); $cancel.Text = 'Cancel'; $cancel.AutoSize = $true; $cancel.DialogResult = 'Cancel'
    $btns.Controls.Add($ok); $btns.Controls.Add($cancel)
    $f.AcceptButton = $ok; $f.CancelButton = $cancel

    $t.Controls.Add($head, 0, 0); $t.Controls.Add($pick, 0, 1); $t.Controls.Add($quick, 0, 2); $t.Controls.Add($info, 0, 3); $t.Controls.Add($btns, 0, 4)
    $f.Controls.Add($t)

    $script:PausePick = $pick; $script:PauseInfo = $info
    $update = {
        $u = Resolve-PausePick
        $w = Format-When $u; if ($w -notmatch ' at ') { $w = 'at ' + $w }   # "Back on at 2:00 PM", "Back on tomorrow at 9:00 AM"
        $script:PauseInfo.Text = 'Back on {0} - in {1}. You will get a reminder a minute before.' -f $w, (Format-Span ($u - (Get-Date)))
    }
    $pick.add_ValueChanged($update)
    & $update
    Set-SettingsLook $f

    $script:SettingsOpen = $true
    try { $r = $f.ShowDialog() } finally { $script:SettingsOpen = $false }
    if ($r -eq [System.Windows.Forms.DialogResult]::OK) { Set-PauseUntil (Resolve-PausePick) }
    $f.Dispose()
}
# The picker shows a time of day; if that time has already passed today, it means tomorrow.
function Resolve-PausePick {
    $u = (Get-Date).Date.Add($script:PausePick.Value.TimeOfDay)
    if ($u -le (Get-Date).AddSeconds(30)) { $u = $u.AddDays(1) }
    $u
}
