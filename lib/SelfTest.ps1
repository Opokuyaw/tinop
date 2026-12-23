# Tinop - SelfTest.ps1
# Checks run by "Tinop.ps1 -SmokeTest": the timer, breaks, routines, music, calls, stats and windows, all without
# showing anything (Headless). Ends with SMOKE OK. Uses a throwaway data folder, never your real settings.

function Assert($cond, [string]$what) { if (-not $cond) { throw "FAILED: $what" } }
function Step-Tick([int]$n = 1) { for ($i = 0; $i -lt $n; $i++) { $script:LastTick = [DateTime]::UtcNow.AddSeconds(-1); Invoke-Tick } }
function Test-Call([scriptblock]$b) { try { & $b } catch { "error: $($_.Exception.Message)" } }                  # (what it returns, or its error)
$script:S.Sound = $false; $script:S.NaturalPause = $false   # (tested on its own below)
Build-Tray
$script:S.IntervalMinutes = 1; $script:S.WarnSeconds = 30; $script:S.BreakMinutes = 1; $script:S.MaxSnoozes = 2
Reset-Cycle

Step-Tick 25;  Assert ($script:Phase -eq 'Sitting') 'still sitting after 25s'
Step-Tick 10;  Assert ($script:Phase -eq 'Warning') 'heads-up shows 30s before'
Invoke-Snooze; Assert ($script:Phase -eq 'Sitting' -and $script:SnoozesUsed -eq 1) 'snooze from heads-up'
Assert ([Math]::Abs((Get-Remaining) - 300) -lt 2) 'snooze adds 5 minutes'

$script:FakeIdle = 9999; Step-Tick
Assert ($script:SatSeconds -eq 0 -and $script:SnoozesUsed -eq 0) 'being away resets the timer'
$script:FakeIdle = 0

Step-Tick 61;  Assert ($script:Phase -eq 'Break') 'break starts when time is up'
Step-Tick 5;   Assert ($script:BreakLeft -eq 60) 'break timer paused while typing in another app'
$script:FakeOwnFg = $true; Step-Tick 5; Assert ([Math]::Abs($script:BreakLeft - 55) -lt 1) 'typing on the break screen itself does not pause it'
$script:FakeOwnFg = $false; $script:BreakLeft = 60
Assert (-not (Invoke-BreakKey 'Q') -and (Get-BreakKeysHint) -like 'Keyboard: S to snooze, K to skip*') 'the break screen says its keys'
Invoke-BreakKey 'W' | Out-Null; Invoke-BreakKey 'W' | Out-Null; Assert ((Get-TodayStats).Water -eq 1) 'W counts one glass of water, once per break'
(Get-TodayStats).Water = 0
$script:FakeIdle = 10
Step-Tick 30;  Assert ([Math]::Abs($script:BreakLeft - 30) -lt 1) 'break timer runs while away'
$script:FakeIdle = 0
Invoke-Snooze; Assert ($script:Phase -eq 'Sitting' -and $script:SnoozesUsed -eq 1) 'snooze from break screen'
Start-Break;   $script:FakeIdle = 10
Step-Tick 61;  Assert ($null -ne $script:BreakDoneAt) 'break completes'
$script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick
Assert ($script:Phase -eq 'Sitting' -and $script:SatSeconds -eq 0) 'back to sitting after break'
Assert ((Get-TodayStats).Done -eq 1 -and (Get-TodayStats).Snoozed -eq 2) 'stats recorded'
Assert ((Get-TodayStats).Moved -eq 1) 'minutes moving are counted (a 1-minute break)'
Assert ((Read-Stats)[(Get-Date).ToString('yyyy-MM-dd')].Moved -eq 1) 'minutes moving are saved'

# "Your week": made-up history, including days from before minutes were counted
$keep = $script:Stats
$script:Stats = @{}
$td = (Get-Date).Date
$fake = @{ 0 = @(4, 1, 0, 9.5); 1 = @(6, 0, 2, $null); 2 = @(0, 0, 0, $null); 3 = @(3, 2, 1, $null); 8 = @(2, 0, 0, $null); 10 = @(3, 1, 0, $null); 20 = @(9, 0, 0, $null) }
foreach ($ago in $fake.Keys) { $v = $fake[$ago]; $script:Stats[$td.AddDays(-$ago).ToString('yyyy-MM-dd')] = @{ Done = $v[0]; Skipped = $v[1]; Snoozed = $v[2]; Moved = $v[3] } }
$wk = Get-WeekSummary
Assert ($wk.Days.Count -eq 7 -and $wk.Days[6].Date -eq $td -and $wk.Days[0].Date -eq $td.AddDays(-6)) 'the week runs from 6 days ago to today'
Assert ($wk.Done -eq 13 -and $wk.Skipped -eq 3 -and $wk.Snoozed -eq 3) 'week totals'
Assert ($wk.PrevDone -eq 5) 'the week before (20 days ago does not count)'
Assert ($wk.Moved -eq 9.5 -and $wk.MovedPartial) 'minutes moving only adds days that were counted, and says so'
Assert ($wk.Best.Done -eq 6 -and $wk.Best.Date -eq $td.AddDays(-1)) 'best day'
Assert ($wk.Streak -eq 5) 'streak (days without the PC are skipped, up to a week of them)'
Assert ((Format-WeekCompare 13 5) -eq '8 more than the week before' -and (Format-WeekCompare 2 5) -eq '3 fewer than the week before' -and
    (Format-WeekCompare 3 0) -eq 'up from 0 the week before' -and (Format-WeekCompare 4 4) -eq 'same as the week before') 'comparing with the week before'
Assert ((Format-Minutes 9.5) -eq '10' -and (Format-Minutes 75) -eq '1h 15') 'minutes are shown simply'
Add-MovedMinutes 2; Assert ($script:Stats[$td.AddDays(-0).ToString('yyyy-MM-dd')].Moved -eq 11.5) 'adding minutes to today'
$script:Stats[$td.ToString('yyyy-MM-dd')].Moved = $null; Add-MovedMinutes 3
Assert ($script:Stats[$td.ToString('yyyy-MM-dd')].Moved -eq 3) 'a day from before counting starts counting from 0'
# a snooze or skip doesn't make an unknown day's minutes known, and "unknown" survives saving and reading back
$script:Stats[$td.ToString('yyyy-MM-dd')].Moved = $null; Add-Stat 'Snoozed'; Add-Stat 'Skipped'
Assert ($null -eq $script:Stats[$td.ToString('yyyy-MM-dd')].Moved) 'snoozing or skipping keeps unknown minutes unknown'
$back = Read-Stats
Assert ($null -eq $back[$td.ToString('yyyy-MM-dd')].Moved -and $back[$td.AddDays(-1).ToString('yyyy-MM-dd')].Done -eq 6) 'unknown minutes stay unknown after saving and reading back'
Assert ((Get-WeekSummary).MovedPartial) 'so Your week still says the minutes are counted from today on'
# records an earlier version saved wrongly: breaks done but 0 minutes -> unknown; a day with no breaks keeps its 0
$script:Stats[$td.ToString('yyyy-MM-dd')].Moved = 0.0; $script:Stats[$td.AddDays(-2).ToString('yyyy-MM-dd')] = @{ Done = 0; Skipped = 1; Snoozed = 2; Moved = 0.0 }; Save-Stats
$back = Read-Stats
Assert ($null -eq $back[$td.ToString('yyyy-MM-dd')].Moved -and $back[$td.AddDays(-2).ToString('yyyy-MM-dd')].Moved -eq 0) 'a wrongly saved 0 is repaired; a real 0 stays'
Show-Week -NoShow
Assert ($script:WeekForm -and $script:WeekData.Done -eq 13) 'the Your week window builds'
Set-WeekDay 6; Assert ($script:WeekFoot.Text -like 'Today: * done, * skipped*') 'a day of the chart can be picked, and its details are shown in words'
Set-WeekDay -1; Assert ($script:WeekFoot.Text -like 'Skipped *arrow keys*') 'and put back'
Assert ((Get-ToastSeconds 'Hi' 'Short.' 7) -eq 7 -and (Get-ToastSeconds 'Health tip' (('word ' * 40).Trim()) 7) -ge 16) 'longer notes stay longer'
$bmp = [System.Drawing.Bitmap]::new(380, 140); $gr = [System.Drawing.Graphics]::FromImage($bmp); Draw-WeekChart $gr 380 140; $gr.Dispose(); $bmp.Dispose()
$script:WeekForm.Dispose(); $script:WeekForm = $null
$script:Stats = @{}; $wk = Get-WeekSummary
Assert ($wk.Done -eq 0 -and -not $wk.Best -and (Format-WeekCompare 0 0) -eq 'nothing yet this week') 'an empty week'
$script:Stats = $keep; Save-Stats
Assert ((Get-Streak) -eq 1) 'streak'

# a longer break every few stand-ups
$script:S.LongBreakOn = $true; $script:S.LongBreakEvery = 3; $script:S.LongBreakMinutes = 2
Assert ($script:SessionsSinceLong -eq 1) 'one session counted after the first break'
Assert (-not (Test-LongBreakDue)) 'no longer break yet'
$script:FakeIdle = 0; Step-Tick 61
Assert ($script:Phase -eq 'Break' -and -not $script:BreakIsLong -and $script:BreakTotal -eq 60) 'second break is a normal one'
$script:FakeIdle = 10; Step-Tick 61; $script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick
Assert ($script:SessionsSinceLong -eq 2 -and (Test-LongBreakDue)) 'third break will be longer'
Assert ((Get-StatusText) -like '*(a longer one)') 'tray says the next break is longer'
$script:FakeIdle = 0; Step-Tick 35
Assert ($script:Phase -eq 'Warning' -and $script:WarnTitle.Text -like 'Longer break in*') 'heads-up says a longer break is coming'
Step-Tick 30
Assert ($script:Phase -eq 'Break' -and $script:BreakIsLong -and $script:BreakTotal -eq 120) 'longer break uses its own length'
Invoke-Skip
Assert (Test-LongBreakDue) 'a skipped longer break stays due'
Step-Tick 61; Assert ($script:BreakIsLong) 'next break is the longer one again'
$script:FakeIdle = 10; Step-Tick 121; $script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick
Assert ($script:SessionsSinceLong -eq 0 -and -not (Test-LongBreakDue)) 'count starts again after a longer break'
$script:S.LongBreakMinutes = 10; $script:SessionsSinceLong = 2
$script:FakeIdle = 400; Step-Tick; Assert ($script:SessionsSinceLong -eq 2) 'a short time away does not count as a longer break'
$script:FakeIdle = 700; Step-Tick; Assert ($script:SessionsSinceLong -eq 0) 'being away that long counts as a longer break'
$script:S.LongBreakOn = $false; $script:SessionsSinceLong = 5
Assert (-not (Test-LongBreakDue)) 'longer breaks can be turned off'
$script:S.LongBreakOn = $true; $script:S.LongBreakEvery = 4; $script:SessionsSinceLong = 0; $script:FakeIdle = 0
Reset-Cycle

# on a call, presenting or full screen: the break and its heads-up wait
Assert ($script:S.HoldWhenBusy) 'waiting during calls is on by default'
$script:Phase = 'Sitting'; Reset-Cycle; $script:FakeIdle = 0
Step-Tick 25; $script:FakeBusy = 'call:Teams'
Step-Tick 10; Assert ($script:Phase -eq 'Sitting' -and $script:HeldFor -eq 'call:Teams') 'no heads-up during a call'
Assert ((Get-StatusText) -eq 'Break waiting - your mic or camera is in use (Teams)') 'the tray says why the break is waiting'
Step-Tick 600; Assert ($script:Phase -eq 'Sitting') 'no break during a long call'
$script:FakeIdle = 9999; $sat = $script:SatSeconds; Step-Tick 5
Assert ($script:SatSeconds -gt $sat) 'sitting quietly in a call does not count as being away'
$script:FakeIdle = 0; $script:FakeBusy = ''; $script:ThereAt = [DateTime]::MinValue
Step-Tick; Assert ($script:Phase -eq 'Warning' -and -not $script:HeldFor) 'call over: the heads-up comes first'
Step-Tick 31; Assert ($script:Phase -eq 'Break') 'then the break'
Invoke-Skip
$script:FakeBusy = 'present'; Step-Tick 61; Assert ($script:Phase -eq 'Sitting' -and (Get-StatusText) -eq "Break waiting - you're presenting") 'presenting holds the break'
$script:FakeBusy = 'fullscreen'; Assert ((Get-StatusText) -eq "Break waiting - you're presenting") 'status updates on the next tick'
Step-Tick; Assert ((Get-StatusText) -eq 'Break waiting - a full-screen app is open') 'a full-screen app holds the break'
$script:S.HoldWhenBusy = $false; Step-Tick 35
Assert ($script:Phase -eq 'Break') 'with the option off, breaks come anyway'
Invoke-Skip
$script:FakeBusy = ''; $script:S.HoldWhenBusy = $true; $script:SessionsSinceLong = 0
Reset-Cycle

$script:S.ActiveHoursOn = $true
$script:S.ActiveStart = (Get-Date).AddHours(1).ToString('HH:mm'); $script:S.ActiveEnd = (Get-Date).AddHours(2).ToString('HH:mm')
Assert (-not (Test-ActiveHours)) 'outside active hours'
$script:S.ActiveStart = (Get-Date).AddHours(-1).ToString('HH:mm'); $script:S.ActiveEnd = (Get-Date).AddHours(1).ToString('HH:mm')
Assert (Test-ActiveHours) 'inside active hours'
$script:S.ActiveHoursOn = $false

# turning off until a set time
$script:Phase = 'Sitting'
Set-PauseUntil ((Get-Date).AddMinutes(30))
Assert ($script:PausedUntil -and $script:LastToast -like 'Tinop is off until*') 'turned off until a time'
Assert ((Get-StatusText) -like 'Off until*') 'status says off until'
Step-Tick; Assert (-not $script:PauseWarned) 'no reminder yet'
$script:PausedUntil = (Get-Date).AddSeconds(45); Step-Tick
Assert ($script:PauseWarned -and $script:LastToast -like '*back on in 1 minute*') 'reminded a minute before'
$script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick
Assert ((-not $script:PausedUntil) -and $script:LastToast -eq 'Tinop is back on') 'turned back on at the set time'
$m = Get-TomorrowMorning; Assert ($m -gt (Get-Date) -and $m -lt (Get-Date).AddHours(25)) 'tomorrow morning is in the next day'
Assert (Test-Path (Join-Path $SoundDir 'chime4.wav')) 'sound effects generated'
Assert (Test-Path (Join-Path $SoundDir 'heart.wav')) 'countdown sounds generated'
Suspend-Media; Resume-Media
Assert ($script:PausedMedia.Count -eq 0) 'media pause/resume is safe when nothing was paused'
Assert ($script:S.PauseMedia -and $script:S.ResumeMedia) 'pausing and resuming media is on by default'
Assert (-not $script:S.PauseMusicToo) 'by default breaks pause videos but leave music playing'

# music or video: music keeps playing through a break
function New-FakePlayer([string]$id, [string]$type = '') {
    $o = [pscustomobject]@{ SourceAppUserModelId = $id; T = $type }
    $o | Add-Member ScriptMethod GetPlaybackInfo { [pscustomobject]@{ PlaybackType = $this.T; PlaybackStatus = 'Playing' } }; $o
}
$script:YtMusicAppAt = [DateTime]::UtcNow; $script:YtMusicApp = @{ File = 'x'; Args = 'x'; AppId = 'cinhimbnkkaeohfgghhklpknlkffjgod' }
Assert (Test-MusicPlayer (New-FakePlayer 'Chrome._crx_cinhiknlkffjgod.UserData.Profile3' 'Music')) 'the YouTube Music app is music'
Assert (Test-MusicPlayer (New-FakePlayer 'Spotify.exe')) 'Spotify is music'
Assert (-not (Test-MusicPlayer (New-FakePlayer 'Chrome.UserData.Profile3' 'Music') '')) 'a YouTube video in a Chrome tab is a video (even when Chrome calls it music)'
Assert (Test-MusicPlayer (New-FakePlayer 'MSEdge' 'Music') 'Lofi Beats') 'a music site in a browser (it names an album) is music'
Assert (-not (Test-MusicPlayer (New-FakePlayer 'Microsoft.ZuneMusic_8wekyb3d8bbwe!Microsoft.ZuneMusic' 'Video'))) 'Media Player playing a video is a video'
Assert (Test-MusicPlayer (New-FakePlayer 'Microsoft.ZuneMusic_8wekyb3d8bbwe!Microsoft.ZuneMusic' 'Music')) 'Media Player playing music is music'
Assert (-not (Test-MusicPlayer (New-FakePlayer 'SomeApp.exe' ''))) 'unsure means video (paused)'
Assert (Test-MusicPlayer (New-FakePlayer $script:OwnMediaId '')) "Tinop's own folder player is music"
$script:YtMusicAppAt = [DateTime]::MinValue; $script:YtMusicApp = $null

# music you pause yourself stays paused when the next focus session starts
$keepOn = $script:S.FocusMusicOn; $script:S.FocusMusicOn = $true; $script:S.FocusMusicWhen = 'every'; $script:PausedUntil = $null
$script:MediaSeen = @{}; $script:MediaActAt = [DateTime]::MinValue; $script:PausedMedia = @(); Set-UserPausedMusic $false
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true }; tab = @{ St = 'Playing'; Music = $false } }
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true }; tab = @{ St = 'Paused'; Music = $false } }
Assert (-not (Test-UserPausedMusic)) 'pausing a video is not pausing your music'
Update-MusicPauseState @{ yt = @{ St = 'Paused'; Music = $true }; tab = @{ St = 'Paused'; Music = $false } }
Assert (Test-UserPausedMusic) 'Tinop notices when you pause your music'
$script:MusicRequests.Clear(); $script:MusicSkipped = $null
Request-FocusMusic 'start'; Request-FocusMusic 'break'
Assert ($script:MusicRequests.Count -eq 0 -and $script:MusicSkipped -eq 'break') 'so it does not start it again at the next focus session or after a break'
$script:UserPausedOn = (Get-Date).Date.AddDays(-1); Request-FocusMusic 'start'
Assert ($script:MusicRequests.Count -eq 1) 'a new day starts fresh'
Set-UserPausedMusic $true; Request-FocusMusic 'manual'
Assert (-not (Test-UserPausedMusic) -and $script:MusicRequests.Count -eq 2) 'Play now always plays, and clears your pause'
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true } }; Set-UserPausedMusic $false
Set-MediaActed 'pause'; Update-MusicPauseState @{ yt = @{ St = 'Paused'; Music = $true } }
Assert (-not (Test-UserPausedMusic)) "a pause Tinop made itself isn't taken for yours"
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true } }; Set-MediaActed 'play'
Update-MusicPauseState @{ yt = @{ St = 'Paused'; Music = $true } }
Assert (Test-UserPausedMusic) 'pausing the music Tinop just started after a break is your pause'
Set-UserPausedMusic $false; $script:MediaActAt = [DateTime]::MinValue
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true }; chrome = @{ St = 'Playing'; Music = $false } }
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true }; chrome = @{ St = 'Paused'; Music = $false } }
Assert (-not (Test-UserPausedMusic)) 'pausing a video in the browser still is not pausing your music'
$script:FocusMusicIds['chrome'] = $true
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true }; chrome = @{ St = 'Playing'; Music = $false } }
Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true }; chrome = @{ St = 'Paused'; Music = $false } }
Assert (Test-UserPausedMusic) 'the player focus music started counts as your music when you pause it, even if Windows calls it a video'
$script:MusicRequests.Clear(); Request-FocusMusic 'break'
Assert ($script:MusicRequests.Count -eq 0) 'so your paused music stays paused after the break'
$script:FocusMusicIds = @{}; Set-UserPausedMusic $false; $script:MediaSeen = @{}
$script:MediaActAt = [DateTime]::MinValue; Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true } }; $script:PausedMedia = @('yt')
Update-MusicPauseState @{ yt = @{ St = 'Paused'; Music = $true } }
Assert (-not (Test-UserPausedMusic)) "music a break paused isn't taken for your pause"
$script:PausedMedia = @(); Set-UserPausedMusic $true; Update-MusicPauseState @{ yt = @{ St = 'Playing'; Music = $true } }
Assert (-not (Test-UserPausedMusic)) 'playing your music again clears it'
$script:S.FocusMusicOn = $keepOn; $script:MusicRequests.Clear(); $script:MediaSeen = @{}
foreach ($style in $script:TickStyles.Keys) { Play-Tick $style }   # every countdown sound choice works

# health tips: one halfway between breaks, and no repeats until every tip has been shown
$script:S.IntervalMinutes = 4; $script:S.WarnSeconds = 30; $script:S.TipsOn = $true; $script:FakeIdle = 0; $script:LastToast = ''
Reset-Cycle
Step-Tick 118; Assert ($script:LastToast -ne 'Health tip') 'no tip before halfway'
Step-Tick 4;   Assert ($script:LastToast -eq 'Health tip') 'tip shown halfway between breaks'
$script:LastToast = ''; Step-Tick 3; Assert ($script:LastToast -ne 'Health tip') 'only one tip per break cycle'
$script:TipBag.Clear(); $seen = @{}
for ($i = 0; $i -lt $script:Tips.Count; $i++) { $seen[(Get-NextTip)] = 1 }
Assert ($seen.Count -eq $script:Tips.Count) 'tips do not repeat until all have been shown'

# routines: ready-made rhythms, and anything else counts as Custom
$script:Phase = 'Sitting'
foreach ($rk in $script:Routines.Keys) { $script:S.IntervalMinutes = 1; Set-Routine $rk; Assert ((Get-CurrentRoutine) -eq $rk) "routine $rk applies and is recognised" }
Set-Routine 'pomodoro'
Assert ($script:S.IntervalMinutes -eq 25 -and $script:S.BreakMinutes -eq 5 -and $script:S.LongBreakEvery -eq 4 -and $script:S.LongBreakMinutes -eq 15) 'pomodoro numbers'
Assert ($script:TargetSeconds -eq 1500 -and $script:LastToast -eq 'Routine: Pomodoro') 'switching routine updates the timer and says so'
$script:S.IntervalMinutes = 33; Assert ((Get-CurrentRoutine) -eq 'custom') 'changed numbers count as Custom'
$script:S.IntervalMinutes = 25; $script:S.LongBreakOn = $false; Assert ((Get-CurrentRoutine) -eq 'custom') 'no longer breaks counts as Custom'
# your own routines: save, use, keep after a restart, delete
Assert (-not (Save-MyRoutine 'Exam week' 40 5 $true 3 15)) 'save your own routine'
Assert ((Get-AllRoutines).Contains('my:Exam week')) 'your routine is listed'
Set-Routine 'my:Exam week'
Assert ($script:S.IntervalMinutes -eq 40 -and $script:S.LongBreakMinutes -eq 15 -and (Get-CurrentRoutine) -eq 'my:Exam week') 'switch to your routine'
Assert ((Save-MyRoutine 'Pomodoro' 41 5 $true 3 15) -like '*own routines*') 'cannot reuse a built-in name'
Assert ((Save-MyRoutine 'Copy' 30 2 $true 4 10) -like '*already*Balanced*') 'no duplicates of an existing routine'
Assert (-not (Save-MyRoutine 'No long ones' 35 3 $false 4 10)) 'save a routine without longer breaks'
Assert ((Get-RoutineKey 35 3 $false 9 9) -eq 'my:No long ones') 'without longer breaks, those two numbers do not matter'
$s2 = Read-Settings
Assert (@($s2.MyRoutines).Count -eq 2 -and @($s2.MyRoutines)[0].Name -eq 'Exam week') 'your routines are kept in settings.json'
Remove-MyRoutine 'No long ones'
$s2 = Read-Settings
Assert (@($s2.MyRoutines).Count -eq 1 -and @($s2.MyRoutines)[0].Interval -eq 40) 'a single saved routine survives a restart'
Update-RoutineMenu
Assert (@($script:MiRoutine.DropDownItems | Where-Object { $_.Tag -eq 'my:Exam week' -and $_.Checked }).Count -eq 1) 'tray menu lists and ticks your routine'
Remove-MyRoutine 'Exam week'
Assert ((Get-MyRoutines).Count -eq 0) 'delete your routine'

# focus music: starts when you start work and after breaks, as you choose
Assert (-not $script:Defaults.FocusMusicOn -and $script:Defaults.FocusMusicWhen -eq 'login') 'focus music is off by default, and plays only when the laptop starts'
$script:S.FocusMusicWhen = 'every'
$script:S.IntervalMinutes = 1; $script:S.WarnSeconds = 30; $script:S.BreakMinutes = 1; $script:S.LongBreakOn = $false
$script:Phase = 'Sitting'; Reset-Cycle; $script:MusicRequests.Clear()
$script:FakeIdle = 0; $script:MusicArmed = $true; Step-Tick
Assert ($script:MusicRequests.Count -eq 0) 'no music while focus music is off'
$script:S.FocusMusicOn = $true
$script:FakeIdle = 9999; Step-Tick; Assert ($script:MusicRequests.Count -eq 0) 'no music while you are away'
$script:FakeIdle = 0; Step-Tick; Assert ((@($script:MusicRequests) -join ',') -eq 'start') 'music starts when you come back to work'
Step-Tick 3; Assert ($script:MusicRequests.Count -eq 1) 'only once per focus session'
Start-Break; $script:FakeIdle = 10; Step-Tick 61; $script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick
Assert ($script:Phase -eq 'Sitting' -and (@($script:MusicRequests) -join ',') -eq 'start,break') 'music starts again after a break'
$script:S.FocusMusicWhen = 'start'; $script:MusicRequests.Clear()
Start-Break; Step-Tick 61; $script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick
Assert ($script:MusicRequests.Count -eq 0) "'only when I start work' leaves breaks alone"
$script:S.FocusMusicWhen = 'manual'; $script:FakeIdle = 9999; Step-Tick; $script:FakeIdle = 0; Step-Tick
Assert ($script:MusicRequests.Count -eq 0) "'only when I ask' never starts by itself"
# 'once, when my laptop starts'
$script:S.FocusMusicWhen = 'login'; $script:LoginMusicDone = $false; $script:FakeWithWindows = $true; $script:MusicRequests.Clear()
$script:FakeIdle = 0; $script:MusicArmed = $true; Step-Tick
Assert ((@($script:MusicRequests) -join ',') -eq 'start') 'music plays when the laptop starts'
$script:FakeIdle = 9999; Step-Tick; $script:FakeIdle = 0; Step-Tick
Start-Break; Step-Tick 61; $script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick
$script:LastTick = [DateTime]::UtcNow.AddMinutes(-10); Invoke-Tick; $script:FakeIdle = 0; Step-Tick
Assert ($script:MusicRequests.Count -eq 1) 'and never again by itself: not after you were away, a break, closing an app or sleep'
Request-FocusMusic 'manual'; Assert ($script:MusicRequests.Count -eq 2) 'Play now still plays'
$script:LoginMusicDone = $false; $script:FakeWithWindows = $false; $script:MusicRequests.Clear(); Request-FocusMusic 'start'
Assert ($script:MusicRequests.Count -eq 0) 'Tinop restarted by hand (not with Windows) does not start music'
$script:LoginMusicDone = $false; $script:FakeWithWindows = $true; $keepAt = $script:TinopStartedAt; $script:TinopStartedAt = (Get-Date).AddHours(-2)
Request-FocusMusic 'start'; Assert ($script:MusicRequests.Count -eq 0) 'not hours after the laptop started (Tinop was off or outside your hours then)'
$script:TinopStartedAt = $keepAt; $script:FakeWithWindows = $false
Assert (@($script:MusicLogLines -match 'not playing - Tinop wasn''t started with Windows').Count -and @($script:MusicLogLines -match 'not playing - more than 30 min').Count -and @($script:MusicLogLines -match '^start: starting your music').Count) 'music.log says why music did or did not play'
$script:S.FocusMusic = 'D:\Some music'
Request-FocusMusic 'manual'; Assert ($script:MusicRequests.Count -eq 1) 'Play now always works'
Assert ($script:LastMusicTarget -eq 'D:\Some music') 'Tinop plays the music you chose (not just whatever played last)'
Request-FocusMusic 'try' ''; Assert ($script:LastMusicTarget -eq '') 'Try it now with an empty box means carry on with the last music'
$script:S.FocusMusic = ''; $script:MusicRequests.Clear(); Request-FocusMusic 'manual'
$script:S.FocusMusicWhen = 'every'; Set-PauseUntil ((Get-Date).AddMinutes(30)); $script:MusicRequests.Clear()
Request-FocusMusic 'break'; Assert ($script:MusicRequests.Count -eq 0) 'no focus music while Tinop is turned off'
Clear-Pause
Assert ((Get-MusicKeyword 'https://open.spotify.com/playlist/37i9dQZF1DX8Uebhn9wzrS?si=1') -eq 'spotify') 'Spotify link is matched to the Spotify app'
Assert ((Get-MusicKeyword 'spotify:playlist:37i9dQZF1DX8Uebhn9wzrS') -eq 'spotify') 'Spotify app link'
Assert ((Get-MusicKeyword 'https://www.youtube.com/watch?v=jfKfPfyJRdk') -eq '') 'a web link opens fresh'
Assert ((Get-MusicKeyword 'C:\Program Files\AIMP\AIMP.exe') -eq 'AIMP') 'a music app is matched by its name'
Assert ((Get-MusicKeyword 'D:\Music\rain.mp3') -eq '') 'a song file just opens'
$md = Join-Path $DataDir 'music'; [void](New-Item -ItemType Directory -Path (Join-Path $md 'more') -Force)
Set-Content (Join-Path $md 'one.mp3') 'x'; Set-Content (Join-Path $md 'more\two.flac') 'x'; Set-Content (Join-Path $md 'notes.txt') 'x'
[void](New-Item -ItemType Directory -Path (Join-Path $md '__MACOSX') -Force); Set-Content (Join-Path $md '__MACOSX\._one.mp3') 'x'; Set-Content (Join-Path $md '._two.mp3') 'x'
$songs = @(Get-MusicFiles $md)
Assert ($songs.Count -eq 2 -and -not ($songs -like '*notes.txt') -and -not ($songs -like '*._*')) 'a music folder: its songs, without Mac zip leftovers'
Assert ((Test-MusicFolder $md) -and (Test-MusicFolder (Join-Path $md 'one.mp3')) -and -not (Test-MusicFolder (Join-Path $md 'notes.txt')) -and
    -not (Test-MusicFolder 'https://www.youtube.com/watch?v=x') -and -not (Test-MusicFolder 'spotify:playlist:x')) 'Tinop plays folders, songs and playlist files itself'
[IO.File]::WriteAllLines((Join-Path $md 'mix.m3u'), [string[]]@('#EXTM3U', 'one.mp3', (Join-Path $md 'more\two.flac'), 'missing.mp3', 'notes.txt'))
$songs = @(Get-MusicFiles (Join-Path $md 'mix.m3u'))
Assert ($songs.Count -eq 2 -and ($songs -like '*one.mp3') -and ($songs -like '*two.flac')) 'a playlist file: its songs that exist, relative paths too'
Assert (@(Get-MusicFiles (Join-Path $md 'one.mp3')).Count -eq 1) 'a single song'
$many = Join-Path $DataDir 'many'; [void](New-Item -ItemType Directory -Path $many -Force)
1..30 | ForEach-Object { Set-Content (Join-Path $many ('{0:00}.mp3' -f $_)) 'x' }
$orders = @(1..4 | ForEach-Object { (Get-MusicFiles $many) -join '|' }) | Select-Object -Unique
Assert ($orders.Count -gt 1) 'songs are shuffled'
[void](New-Item -ItemType Directory -Path (Join-Path $DataDir 'empty') -Force)
Assert (@(Get-MusicFiles (Join-Path $DataDir 'empty')).Count -eq 0) 'an empty folder has nothing to play'
Assert ($script:S.FocusMusicVolume -eq 60) 'music has its own volume'
Assert ((Resolve-MusicTarget ' "https://www.youtube.com/watch?v=x" ') -eq 'https://www.youtube.com/watch?v=x') 'links are tidied up'
# playlist links start that playlist
Assert ($script:S.FocusMusicStart -eq 'playlist') 'starting your playlist is the default'
Assert ((Resolve-MusicTarget 'spotify:playlist:37i9dQZF1DX8Uebhn9wzrS') -eq 'spotify:playlist:37i9dQZF1DX8Uebhn9wzrS:play') 'a Spotify playlist starts by itself'
Assert ((Resolve-MusicTarget 'spotify:track:4uLU6hMCjMI75M1A2tKUQC') -eq 'spotify:track:4uLU6hMCjMI75M1A2tKUQC') 'a Spotify song link is opened as it is'
$sp = Resolve-MusicTarget 'https://open.spotify.com/playlist/37i9dQZF1DX8Uebhn9wzrS?si=abc123'
if (Test-LinkApp 'spotify') { Assert ($sp -eq 'spotify:playlist:37i9dQZF1DX8Uebhn9wzrS:play') 'a Spotify web link opens in the app and starts' }
else { Assert ($sp -like 'https://open.spotify.com/*') 'without the app, a Spotify link opens in the browser' }
Assert ((Resolve-MusicTarget 'https://www.youtube.com/playlist?list=PLabc123') -eq 'https://www.youtube.com/watch?list=PLabc123') 'a YouTube playlist link starts playing'
$script:YtMusicAppAt = [DateTime]::UtcNow; $script:YtMusicApp = $null    # as if the YouTube Music app isn't installed
Assert ((Resolve-MusicTarget 'https://music.youtube.com/playlist?list=PLxyz&si=q') -eq 'https://music.youtube.com/watch?list=PLxyz&si=q') 'a YouTube Music playlist link starts playing'
$script:YtMusicApp = @{ File = 'C:\Chrome\chrome_proxy.exe'; Args = '--profile-directory="Profile 3" --app-id=cinhimbnkkaeohfgghhklpknlkffjgod'; AppId = 'cinhimbnkkaeohfgghhklpknlkffjgod' }
$yl = Resolve-MusicTarget 'https://music.youtube.com/playlist?list=PLxyz'
Assert ($yl -is [hashtable] -and $yl.File -eq 'C:\Chrome\chrome_proxy.exe' -and
    $yl.Args -eq '--profile-directory="Profile 3" --app-id=cinhimbnkkaeohfgghhklpknlkffjgod --app-launch-url-for-shortcuts-menu-item="https://music.youtube.com/watch?list=PLxyz"') 'with the YouTube Music app installed, its links open in the app'
$yk = Get-MusicKeyword 'https://music.youtube.com/playlist?list=PLxyz'
Assert ('Chrome._crx_cinhiknlkffjgod.UserData.Profile3' -match $yk -and 'Chrome._crx_cinhimbnkkaeohfgghhklpknlkffjgod' -match $yk -and
    -not ('Chrome.UserData.Profile3' -match $yk)) 'the YouTube Music app is recognised in the media controls (short or full id), not other Chrome tabs'
Assert ((Resolve-MusicTarget 'https://www.youtube.com/playlist?list=PLabc') -is [string]) 'plain YouTube links still open in the browser'
$script:YtMusicAppAt = [DateTime]::MinValue; $script:YtMusicApp = $null
Assert ((Resolve-MusicTarget 'https://www.youtube.com/watch?v=jfKfPfyJRdk') -eq 'https://www.youtube.com/watch?v=jfKfPfyJRdk') 'a YouTube video link is opened as it is'
Assert ((Test-SpecificMusic 'https://music.youtube.com/playlist?list=PLxyz') -and (Test-SpecificMusic 'spotify:playlist:abc') -and
    -not (Test-SpecificMusic 'spotify:') -and -not (Test-SpecificMusic 'C:\Apps\AIMP.exe') -and -not (Test-SpecificMusic '')) 'playlist links are told apart from apps'
$script:S.FocusMusic = 'https://music.youtube.com/playlist?list=PLxyz'
Assert ((Get-MusicSummary) -like 'On - YouTube Music*') 'YouTube Music is named in Settings'
Assert ((Test-LinkApp 'https') -and -not (Test-LinkApp 'tinop-no-such-app')) 'Tinop can tell whether an app opens a kind of link'
$script:S.FocusMusic = 'https://open.spotify.com/playlist/abc'
Assert ((Get-MusicSummary) -eq 'On - Spotify, at work start and after breaks') 'Settings shows what focus music does'
$script:S.FocusMusic = ''; Assert ((Get-MusicSummary) -like '*whatever you played last*') 'empty means carry on with the last music'
Show-MusicSettings $null -NoShow; Assert ($script:LastMusicForm.Text -eq 'Tinop - Focus music') 'focus music window builds'
$script:LastMusicForm.Dispose()
Assert ($script:MiMusicSet.Available -and -not $script:MiNextSong.Available) 'tray has a Focus music menu; song controls only while Tinop plays'

# the Focus music window: three plain choices, with honest hints
Assert ((Get-MusicKind '') -eq 'last' -and (Get-MusicKind 'D:\Music') -eq 'local' -and (Get-MusicKind '"D:\Gone\song.mp3"') -eq 'local' -and
    (Get-MusicKind '\\server\music') -eq 'local' -and (Get-MusicKind 'https://music.youtube.com/playlist?list=x') -eq 'link' -and (Get-MusicKind 'spotify:playlist:x') -eq 'link') 'a saved choice opens on the right option'
$script:YtMusicAppAt = [DateTime]::UtcNow; $script:YtMusicApp = $null
Assert ((Get-MusicLinkHint 'https://music.youtube.com/playlist?list=x') -like '*browser*') 'YouTube Music without the app: opens in the browser'
$script:YtMusicApp = @{ File = 'x'; Args = 'x'; AppId = 'cinhimbnkkaeohfgghhklpknlkffjgod' }
Assert ((Get-MusicLinkHint 'https://music.youtube.com/playlist?list=x') -like '*YouTube Music app*') 'YouTube Music with the app: says it opens in the app'
$script:YtMusicAppAt = [DateTime]::MinValue; $script:YtMusicApp = $null
Assert ((Get-MusicLinkHint 'https://example.com/radio') -like '*press play*' -and (Get-MusicLinkHint '') -like '*Copy link*') 'other links say you may need to press play'
if (-not (Test-LinkApp 'spotify')) { Assert ((Get-MusicLinkHint 'https://open.spotify.com/playlist/x') -like "*won't start by itself*") 'Spotify without its app says plainly it will not start by itself' }
foreach ($case in @(@{ T = $md; K = 'KLocal' }, @{ T = 'https://www.youtube.com/playlist?list=x'; K = 'KLink' }, @{ T = ''; K = 'KLast' })) {
    $script:S.FocusMusic = $case.T; $script:S.FocusMusicOn = $true
    Show-MusicSettings $null -NoShow
    $mc = $script:MusicCtl
    Assert ($mc[$case.K].Checked -and (& $mc.GetTarget) -eq $case.T) "the window opens on '$($case.K)' and keeps what was saved"
    Assert ($mc.StartBox.Visible -eq ($case.K -ne 'KLast') -or -not $script:LastMusicForm.Visible) 'start-fresh / carry-on only shows for a folder or a link'
    $script:LastMusicForm.Dispose()
}
$script:S.FocusMusicOn = $false; Show-MusicSettings $null -NoShow
Assert ($script:MusicCtl.MusicOff -and -not $script:MusicCtl.KLocal.Enabled -and -not $script:MusicCtl.When.Enabled) 'with focus music off, the choices are greyed out'
$script:LastMusicForm.Dispose()
Update-MusicMenu
Assert ($script:MiMusicSet.Text -eq 'Turn on focus music...' -and -not $script:MiPlayMusic.Available) 'off: the tray only offers to turn it on'
$script:S.FocusMusicOn = $true; Update-MusicMenu
Assert ($script:MiMusicSet.Text -eq 'Change music...') 'on: the tray offers Play now and Change music'
$script:S.FocusMusicOn = $false; $script:S.FocusMusic = ''
foreach ($dk in $script:Defaults.Keys) { $script:S[$dk] = $script:Defaults[$dk] }
Assert ((Get-CurrentRoutine) -eq 'balanced') 'the default settings are the Balanced routine'

# the brand font: Tinop's own Poppins, used without installing anything
if (Test-Path (Join-Path $script:FontDir 'Poppins-Regular.ttf')) {
    Assert ($script:FontFamilies.ContainsKey('Poppins') -and $script:FontFamilies.ContainsKey('Poppins SemiBold')) "Tinop loads its own Poppins"
    $fb = Fnt 10; $fs = Fnt 10 'Bold'
    Assert ($fb.Name -eq 'Poppins' -and $fs.Name -eq 'Poppins SemiBold') 'text uses Poppins, and SemiBold for bold'
    Assert ($script:FontWpf -like 'file:///*/fonts/#Poppins') 'the break screen reads Poppins from the fonts folder'
    Assert ((Test-Call { Get-FontUri 'D:\Tom & Jerry\fonts' }) -eq 'file:///D:/Tom%20%26%20Jerry/fonts/#Poppins') 'also when there is an & in the path (the animated break screen could never open there)'
    Assert (Test-Path (Join-Path $script:FontDir 'OFL.txt')) "Poppins' licence travels with it"
    $fb.Dispose(); $fs.Dispose()
}

# sitting time, longest stretch, snooze hours: kept per day
$keepStats = $script:Stats; $script:Stats = @{}
Add-SittingTime 600 600; Add-SittingTime 300 900; Add-SittingTime 60 60
$tday = Get-TodayStats
Assert ([Math]::Round($tday.Sat, 1) -eq 16 -and $tday.Longest -eq 15) 'sitting minutes add up; the longest unbroken stretch is kept'
Add-Stat 'Snoozed'; Assert ((Get-TodayStats).SnoozeHours[(Get-Date).Hour] -eq 1) 'a snooze is counted in its hour of the day'
Save-Stats; $back = Read-Stats; $bd = $back[(Get-Date).ToString('yyyy-MM-dd')]
Assert ([Math]::Round($bd.Sat, 1) -eq 16 -and $bd.Longest -eq 15 -and $bd.SnoozeHours[(Get-Date).Hour] -eq 1) 'sitting time and snooze hours survive saving and reading back'
$script:Stats = @{ '2026-01-05' = @{ Done = 3; Skipped = 0; Snoozed = 1; Moved = $null } }
$od = Get-StatDay '2026-01-05'
Assert ($od.Sat -eq 0 -and $od.SnoozeHours.Count -eq 24 -and $od.Water -eq 0 -and $od.Done -eq 3) 'a day saved by an older version gets the new fields'
$script:Stats = @{}; foreach ($i in 1..600) { Add-SittingTime 1 $i }; $sat = (Get-TodayStats).Sat
Assert ([Math]::Abs($sat - 10) -lt 0.01) "ten minutes at your desk, second by second, are ten minutes ($sat)"
# insights for "Your week"
$k0 = (Get-Date).ToString('yyyy-MM-dd'); $k1 = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd')
$script:Stats = @{}; $d0 = Get-StatDay $k0; $d1 = Get-StatDay $k1
$d0.SnoozeHours[15] = 2; $d1.SnoozeHours[15] = 2; $d1.SnoozeHours[10] = 1
$d0.Done = 2; $d0.Sat = 200; $d0.Longest = 50; $script:S.DailyGoal = 8
$w = Get-WeekSummary
Assert ($w.SnoozePeak -eq 15 -and $w.Today.Sat -eq 200) 'the hour you snooze most this week is found'
Assert ((Get-Insight $w) -like 'You snooze most around 3 pm*') 'the suggestion names that hour'
$d0.Longest = 100; Assert ((Get-Insight (Get-WeekSummary)) -like '*longest stretch*1h 40*') 'a long stretch sitting comes first'
$d0.Longest = 50; $d0.SnoozeHours[15] = 0; $d1.SnoozeHours[15] = 0
Assert ((Get-WeekSummary).SnoozePeak -eq -1 -and (Get-Insight (Get-WeekSummary)) -eq '6 more breaks to reach today''s goal.') 'no clear snooze hour: how many breaks are left'
$d0.Done = 8; Assert ((Get-Insight (Get-WeekSummary)) -like "Today's goal reached*") 'goal reached'
Show-Week -NoShow; $script:WeekForm.Dispose(); $script:WeekForm = $null
Assert ((Format-Duration 45) -eq '45 min' -and (Format-Duration 65) -eq '1h 05') 'durations read naturally'
# water: counted per day, from the break screen or the tray menu
$script:Stats = @{}
Assert ((Add-Water) -eq 1 -and (Add-Water) -eq 2 -and (Get-WeekSummary).Water -eq 2) 'glasses of water add up today and this week'
Update-Tray -Menu; Assert ($script:MiWater.Available -and $script:MiWater.Text -like '*(2 today)') 'the tray menu shows the glasses so far'
$script:S.WaterOn = $false; Update-Tray -Menu; Assert (-not $script:MiWater.Available) 'the water counter can be turned off'; $script:S.WaterOn = $true
Assert ((Format-Glasses 1) -eq '1 glass' -and (Format-Glasses 3) -eq '3 glasses') 'one glass, three glasses'
# end of the day: one nudge with a summary, after the hours you set
$script:Stats = @{}; $script:S.EndOfDayOn = $true; $script:S.EndOfDayHours = 8; $script:LastToast = ''
$dd = Get-StatDay (Get-Date).ToString('yyyy-MM-dd'); $dd.Sat = 470; $dd.Done = 6; $dd.Longest = 55; $dd.Water = 2
Test-EndOfDay; Assert ($script:LastToast -eq '') 'no nudge before 8 hours'
$dd.Sat = 481; Test-EndOfDay; Assert ($script:LastToast -eq "That's 8h 01 at your desk today" -and $dd.Wrapped -eq 1) 'after 8 hours: a nudge to wrap up'
Assert ((Get-DaySummary) -eq '6 breaks done, longest stretch sitting 55 min, 2 glasses of water.') 'the summary of the day'
$script:LastToast = ''; Test-EndOfDay; Test-EndOfDay -HoursOver; Assert ($script:LastToast -eq '') 'only once a day'
$dd.Wrapped = 0; Test-EndOfDay -HoursOver; Assert ($script:LastToast -eq "That's it for today") 'when your hours end: the summary'
$dd.Wrapped = 0; $dd.Sat = 600; $script:S.EndOfDayOn = $false; $script:LastToast = ''; Test-EndOfDay; Assert ($script:LastToast -eq '') 'the nudge can be turned off'
$script:S.EndOfDayOn = $true
$script:Stats = $keepStats; Save-Stats

# activities: every one names a body area, and breaks rotate around the body
Assert (-not @(@($script:Activities) + @($script:LongActivities) | Where-Object { -not $_.T -or -not $_.A })) 'every activity has words and a body area'
$areas = foreach ($i in 1..12) { (Select-Activity).A }
$same = 0; for ($i = 1; $i -lt $areas.Count; $i++) { if ($areas[$i] -eq $areas[$i - 1]) { $same++ } }
Assert ($same -eq 0) 'one break after another works a different part of the body'
Assert ((Select-Activity -Long).T -and $script:BreakActivity -ne 'x') 'longer breaks have their own activities'

# calendar: reading a calendar link's file
Assert (-not $script:S.CalendarOn -and (Test-CalendarOn) -eq $false) 'the calendar is off until a link is set'
$ics = @"
BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VTIMEZONE
TZID:Europe/London
BEGIN:STANDARD
DTSTART:19701025T020000
TZOFFSETTO:+0000
END:STANDARD
END:VTIMEZONE
BEGIN:VEVENT
UID:utc-1
DTSTART:20260302T090000Z
DTEND:20260302T093000Z
SUMMARY:Stand-up mee
 ting\, team
END:VEVENT
BEGIN:VEVENT
UID:win-1
DTSTART;TZID=W. Europe Standard Time:20260302T100000
DTEND;TZID=W. Europe Standard Time:20260302T110000
SUMMARY:Planning
BEGIN:VALARM
TRIGGER:-PT10M
SUMMARY:Alarm text that must not become the title
END:VALARM
END:VEVENT
BEGIN:VEVENT
UID:lon-1
DTSTART;TZID=Europe/London:20260302T140000
DURATION:PT45M
SUMMARY:London call
END:VEVENT
BEGIN:VEVENT
UID:weekly-1
DTSTART:20260302T150000
DTEND:20260302T153000
RRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=4
EXDATE:20260304T150000
SUMMARY:Weekly sync
END:VEVENT
BEGIN:VEVENT
UID:weekly-1
RECURRENCE-ID:20260309T150000
DTSTART:20260309T160000
DTEND:20260309T163000
SUMMARY:Weekly sync (moved)
END:VEVENT
BEGIN:VEVENT
UID:monthly-1
DTSTART:20260106T120000
DTEND:20260106T130000
RRULE:FREQ=MONTHLY;BYDAY=1TU
SUMMARY:Monthly review
END:VEVENT
BEGIN:VEVENT
UID:daily-1
DTSTART:20260301T080000
DTEND:20260301T081500
RRULE:FREQ=DAILY;INTERVAL=2;UNTIL=20260305T235959
SUMMARY:Every other day
END:VEVENT
BEGIN:VEVENT
UID:free-1
DTSTART:20260303T100000
DTEND:20260303T110000
TRANSP:TRANSPARENT
SUMMARY:Focus time (free)
END:VEVENT
BEGIN:VEVENT
UID:cancel-1
DTSTART:20260303T110000
DTEND:20260303T120000
STATUS:CANCELLED
SUMMARY:Cancelled
END:VEVENT
BEGIN:VEVENT
UID:allday-1
DTSTART;VALUE=DATE:20260303
DTEND;VALUE=DATE:20260304
SUMMARY:Holiday
END:VEVENT
END:VCALENDAR
"@
$cal = ConvertFrom-Ics $ics
$ms = @(Get-CalendarMeetings $cal ([datetime]'2026-03-01') ([datetime]'2026-03-12'))
$by = { param($title) @($ms | Where-Object { $_.Title -eq $title }) }
$su = @(& $by 'Stand-up meeting, team')
Assert ($su.Count -eq 1 -and $su[0].Start -eq [DateTime]::SpecifyKind([datetime]'2026-03-02T09:00:00', 'Utc').ToLocalTime()) 'a UTC meeting, its folded and escaped title read back'
$pl = @(& $by 'Planning')
$wet = [TimeZoneInfo]::FindSystemTimeZoneById('W. Europe Standard Time')
Assert ($pl.Count -eq 1 -and $pl[0].Start -eq [TimeZoneInfo]::ConvertTime([datetime]'2026-03-02T10:00:00', $wet, [TimeZoneInfo]::Local) -and ($pl[0].End - $pl[0].Start).TotalMinutes -eq 60) 'a meeting in a Windows time zone; an alarm inside it is ignored'
$lc = @(& $by 'London call')
Assert ($lc.Count -eq 1 -and $lc[0].Start -eq [DateTime]::SpecifyKind([datetime]'2026-03-02T14:00:00', 'Utc').ToLocalTime() -and ($lc[0].End - $lc[0].Start).TotalMinutes -eq 45) 'a meeting in a named time zone (Europe/London), with a duration'
$wk = @($ms | Where-Object { $_.Title -like 'Weekly sync*' } | ForEach-Object { $_.Start.ToString('MM-dd HH:mm') })
Assert (($wk -join ',') -eq '03-02 15:00,03-09 16:00,03-11 15:00') "a weekly series: one deleted, one moved, stops after 4 ('$($wk -join ',')')"
$mo = @((& $by 'Monthly review') | ForEach-Object { $_.Start.ToString('MM-dd') })
Assert (($mo -join ',') -eq '03-03') "monthly on the first Tuesday ('$($mo -join ',')')"
$dy = @((& $by 'Every other day') | ForEach-Object { $_.Start.ToString('MM-dd') })
Assert (($dy -join ',') -eq '03-01,03-03,03-05') "every other day until a date ('$($dy -join ',')')"
Assert ([IcsFile]::Repeats([datetime]'2026-03-02 15:00', 'FREQ=WEEKLY;BYDAY=MO', [datetime]::MinValue, [datetime]'2026-04-07').Count -eq 6) 'a weekly meeting with no end keeps repeating (not cut short)'
Assert (-not (& $by 'Focus time (free)') -and -not (& $by 'Cancelled') -and -not (& $by 'Holiday')) 'free time, cancelled meetings and all-day events are not meetings'
Assert ((ConvertTo-CalendarUrl 'webcal://p01-caldav.icloud.com/x.ics') -eq 'https://p01-caldav.icloud.com/x.ics' -and -not (ConvertTo-CalendarUrl 'http://example.com/x.ics')) 'Apple webcal links work; plain http is refused'

# calendar: repeats the way Outlook writes them, and big calendars
$days = { param([string]$start, [string]$rule, [string]$until) @([IcsFile]::Repeats([datetime]$start, $rule, [datetime]::MinValue, [datetime]$until) | ForEach-Object { $_.ToString('yy-MM-dd') }) -join ' ' }
$r1 = & $days '2026-01-06 10:00' 'FREQ=MONTHLY;BYDAY=TU;BYSETPOS=1' '2026-04-30'; Assert ($r1 -eq '26-01-06 26-02-03 26-03-03 26-04-07') "the first Tuesday of the month, not every Tuesday ('$r1')"
$r1 = & $days '2026-01-30 10:00' 'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1' '2026-04-30 23:00'; Assert ($r1 -eq '26-01-30 26-02-27 26-03-31 26-04-30') "the last working day of the month ('$r1')"
$r1 = & $days '2026-01-06 10:00' 'FREQ=MONTHLY;COUNT=3;BYDAY=TU;BYSETPOS=1' '2027-01-01'; Assert ($r1 -eq '26-01-06 26-02-03 26-03-03') "three times and then no more ('$r1')"
$r1 = & $days '2025-05-06 10:00' 'FREQ=YEARLY;BYDAY=TU;BYMONTH=5;BYSETPOS=1' '2027-01-01'; Assert ($r1 -eq '25-05-06 26-05-05') "the first Tuesday of May, every year ('$r1')"
$r1 = & $days '2025-11-27 10:00' 'FREQ=YEARLY;BYMONTH=11;BYDAY=4TH' '2027-01-01'; Assert ($r1 -eq '25-11-27 26-11-26') "the fourth Thursday of November ('$r1')"
$r1 = & $days '2026-02-13 10:00' 'FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13' '2026-12-31'; Assert ($r1 -eq '26-02-13 26-03-13 26-11-13') "Friday the 13th ('$r1')"
$r1 = & $days '2026-03-03 10:00' 'FREQ=WEEKLY;INTERVAL=2;WKST=SU;BYDAY=SU,TU' '2026-03-31'; Assert ($r1 -eq '26-03-03 26-03-15 26-03-17 26-03-29') "every other week, with weeks that start on Sunday ('$r1')"
$r1 = & $days '2026-01-31 10:00' 'FREQ=MONTHLY' '2026-06-01'; Assert ($r1 -eq '26-01-31 26-03-31 26-05-31') "monthly on the 31st: only in months that have one ('$r1')"
$r1 = & $days '2024-02-29 10:00' 'FREQ=YEARLY' '2029-01-01'; Assert ($r1 -eq '24-02-29 28-02-29') "a yearly 29 February ('$r1')"
$tk = ConvertFrom-Ics "BEGIN:VCALENDAR`nBEGIN:VEVENT`nUID:t`nDTSTART;TZID=Tokyo Standard Time:20260330T080000`nDURATION:PT30M`nRRULE:FREQ=DAILY;UNTIL=20260330T230000Z`nSUMMARY:Tokyo`nEND:VEVENT`nEND:VCALENDAR"
Assert (@(Get-CalendarMeetings $tk ([datetime]'2026-03-28') ([datetime]'2026-04-03')).Count -eq 2) 'the last one of a series in a time zone ahead of yours is not lost'
$sb = [Text.StringBuilder]::new("BEGIN:VCALENDAR`r`n"); $y0 = (Get-Date).Year - 8
foreach ($i in 1..1500) {
    $d0 = [datetime]::new($y0, 1, 1).AddDays($i % 2800).AddHours(8 + $i % 9)
    [void]$sb.Append("BEGIN:VEVENT`r`nUID:big-$i`r`nDTSTART;TZID=Europe/London:$($d0.ToString('yyyyMMddTHHmmss'))`r`nDTEND;TZID=Europe/London:$($d0.AddMinutes(30).ToString('yyyyMMddTHHmmss'))`r`nSUMMARY:Meeting $i`r`nDESCRIPTION:Some notes that`r`n  go on for more than one line`r`nLOCATION:Room $i`r`n")
    if ($i % 10 -eq 0) { [void]$sb.Append("RRULE:FREQ=$(@('DAILY', 'WEEKLY;BYDAY=MO,WE', 'MONTHLY;BYDAY=TU;BYSETPOS=1')[$i / 10 % 3])`r`n") }
    [void]$sb.Append("BEGIN:VALARM`r`nTRIGGER:-PT10M`r`nACTION:DISPLAY`r`nEND:VALARM`r`nEND:VEVENT`r`n")
}
$sw = [Diagnostics.Stopwatch]::StartNew(); $n = Set-CalendarText ($sb.ToString() + "END:VCALENDAR`r`n")
Assert ($n -eq 1500 -and $script:CalEvents.Count -gt 50 -and $sw.Elapsed.TotalSeconds -lt 3) "a calendar with 1500 events is read without freezing Tinop ($([Math]::Round($sw.Elapsed.TotalSeconds, 1)) s)"
$script:CalRaw = @(); $script:CalEvents = @()

Assert ((Test-Call { [SubNative]::WindowsZone('Africa/Accra') }) -eq 'Greenwich Standard Time' -and (Test-Call { [SubNative]::WindowsZone('Nowhere/Land') }) -eq '') 'names like Africa/Accra are translated by the code Tinop already has (no two-second wait at the first read)'
$script:CalTask = [System.Threading.Tasks.TaskCompletionSource[string]]::new().Task; $script:CalTaskAt = [DateTime]::UtcNow.AddMinutes(-1)
$r1 = Test-Call { Test-CalendarReading }; $script:CalTaskAt = [DateTime]::UtcNow.AddMinutes(-6); $r2 = Test-Call { Test-CalendarReading }
Assert ($r1 -eq $true -and $r2 -eq $false) "a read that gets no answer for 5 minutes doesn't hold up the next one ('$r1', '$r2')"
$script:CalTask = $null

# calendar: a break comes before a meeting, never during it
$script:S.CalendarOn = $true; $script:S.CalendarUrl = 'https://example.com/test.ics'; $script:S.CalendarLead = 10
$script:S.IntervalMinutes = 30; $script:S.BreakMinutes = 2; $script:S.WarnSeconds = 60; $script:S.HoldWhenBusy = $true; $script:FakeBusy = ''; $script:FakeIdle = 0
$script:Phase = 'Sitting'; $script:PulledFor = ''; Reset-Cycle; $script:SatSeconds = 1000
$script:CalEvents = @(@{ Start = (Get-Date).AddMinutes(8); End = (Get-Date).AddMinutes(38); Title = 'Design review'; Key = 'k1' }); $script:CalExpandedAt = [DateTime]::UtcNow
Step-Tick
Assert ($script:Phase -eq 'Warning' -and $script:PulledFor -eq 'k1' -and $script:WarnSub.Text -like '*Design review*before it*') 'a meeting in 8 minutes: the heads-up comes now, naming the meeting'
Step-Tick 61; Assert ($script:Phase -eq 'Break') 'then the break, before the meeting'
Invoke-Skip
$script:CalEvents = @(@{ Start = (Get-Date).AddMinutes(-5); End = (Get-Date).AddMinutes(25); Title = 'Design review'; Key = 'k1' })
$script:SatSeconds = 1780; Step-Tick 30
Assert ($script:Phase -eq 'Sitting' -and $script:HeldFor -eq 'meeting:Design review' -and (Get-StatusText) -like "*you're in a meeting (Design review)") 'during a meeting the break waits'
$script:CalEvents = @(); Step-Tick
Assert ($script:Phase -eq 'Warning') 'when the meeting ends, the heads-up comes'
Hide-Warning; $script:Phase = 'Sitting'; Reset-Cycle; $script:SatSeconds = 300
$script:CalEvents = @(@{ Start = (Get-Date).AddMinutes(8); End = (Get-Date).AddMinutes(38); Title = 'Early'; Key = 'k2' })
Step-Tick; Assert ($script:Phase -eq 'Sitting' -and $script:PulledFor -ne 'k2') 'just after a break, a meeting soon does not bring the next one forward'
$script:S.CalendarOn = $false; $script:S.CalendarUrl = ''; $script:CalEvents = @(); $script:PulledFor = ''; Reset-Cycle

# a natural pause: in the last 3 minutes, a typing pause or an app switch starts the heads-up early
$script:S.NaturalPause = $true; $script:S.IntervalMinutes = 30; $script:S.WarnSeconds = 60; $script:FakeBusy = ''; $script:FakeIdle = 0; $script:FakeFg = 'w1'
$script:Phase = 'Sitting'; Reset-Cycle; $script:SatSeconds = 1500
$script:FakeIdle = 25; Step-Tick; Assert ($script:Phase -eq 'Sitting') 'a pause 5 minutes before the break changes nothing'
$script:FakeIdle = 0; $script:SatSeconds = 1600; Step-Tick 3; Assert ($script:Phase -eq 'Sitting' -and -not $script:NaturalTaken) 'typing in the same app: the break stays on time'
$script:FakeFg = 'w2'; Step-Tick; Assert ($script:Phase -eq 'Warning' -and $script:NaturalTaken -and $script:WarnSub.Text -like 'Good moment*') 'switching apps in the last minutes: the heads-up comes now'
Invoke-Snooze; $script:FakeFg = 'w3'; $script:SatSeconds = $script:TargetSeconds - 150; Step-Tick; Assert ($script:Phase -eq 'Sitting') 'after a snooze, no second early heads-up'
$script:Phase = 'Sitting'; Reset-Cycle; $script:SatSeconds = 1650; $script:FakeIdle = 0; Step-Tick
$script:FakeBusy = 'call:Zoom'; $script:FakeIdle = 30; Step-Tick; Assert (-not $script:NaturalTaken) 'quiet on a call is not a natural pause'
$script:FakeBusy = ''; Step-Tick; Assert ($script:Phase -eq 'Warning' -and $script:NaturalTaken) 'a typing pause in the last minutes: the heads-up comes now'
Hide-Warning; $script:Phase = 'Sitting'; $script:S.NaturalPause = $false; $script:FakeIdle = 0; $script:FakeFg = $null; Reset-Cycle

# keyboard shortcuts
$script:Phase = 'Sitting'; Reset-Cycle; $script:LastToast = ''
Invoke-HotKey 2; Assert ($script:LastToast -eq 'Nothing to snooze yet' -and $script:SnoozesUsed -eq 0) 'Ctrl+Alt+S with no break near: nothing is snoozed'
Invoke-HotKey 1; Assert ($script:Phase -eq 'Break') 'Ctrl+Alt+B: a break now'
Invoke-HotKey 2; Assert ($script:Phase -eq 'Sitting' -and $script:SnoozesUsed -eq 1) 'Ctrl+Alt+S during a break snoozes it'
$script:SnoozesUsed = [int]$script:S.MaxSnoozes; Start-Break; Invoke-HotKey 2; Assert ($script:Phase -eq 'Break' -and $script:LastToast -eq 'No snoozes left') 'no snoozes left: the break stays'
Invoke-Skip; Reset-Cycle
Assert ((ConvertFrom-HotKey 'ctrl + alt + b').Text -eq 'Ctrl+Alt+B' -and (ConvertFrom-HotKey 'Ctrl+Alt+7').Text -eq 'Ctrl+Alt+7' -and (ConvertFrom-HotKey 'Shift+Win+F9').Text -eq 'Win+Shift+F9') 'shortcuts are read and written one way'
Assert (-not (ConvertFrom-HotKey 'Shift+B') -and -not (ConvertFrom-HotKey 'Ctrl+Alt+Shift') -and -not (ConvertFrom-HotKey 'Ctrl+66') -and -not (ConvertFrom-HotKey 'B') -and -not (ConvertFrom-HotKey '')) 'keys that cannot be a shortcut are refused'
$ss = [string][char]0x015B; $script:FakeTyped = @{ 'Ctrl+Alt+S' = $ss }
$plan = Resolve-HotKeys @('Ctrl+Alt+B', 'Ctrl+Alt+S') -Try
Assert ($plan[0].Use.Text -eq 'Ctrl+Alt+B' -and $plan[1].Use.Text -eq 'Ctrl+Alt+Shift+S' -and $plan[1].Note -like "*types `"$ss`"*Ctrl+Alt+Shift+S*") 'keys that type a letter on this keyboard (AltGr) get Shift added'
$script:FakeTyped['Ctrl+Alt+Shift+S'] = $ss.ToUpper(); $plan = Resolve-HotKeys @('Ctrl+Alt+B', 'Ctrl+Alt+S') -Try
Assert (-not $plan[1].Use -and $plan[1].Note -like "*isn't used*") 'and are left out if that types one too'
$script:FakeTyped = $null
$plan = Resolve-HotKeys @('Ctrl+Alt+B', 'ctrl+alt+b') -Try; Assert ($plan[0].Use -and -not $plan[1].Use) 'the same keys are not used twice'
$plan = Resolve-HotKeys @('', 'Ctrl+Alt+S') -Try; Assert (-not $plan[0].Use -and -not $plan[0].Note -and $plan[1].Use) 'a cleared box: no shortcut, no complaint'
$script:S.HotKeyBreak = 'Ctrl+Shift+F9'; Start-HotKeys; Assert ((Get-HotKeyText 1) -eq 'Ctrl+Shift+F9' -and (Get-HotKeyText 2) -eq 'Ctrl+Alt+S') 'your own shortcut is the one used'
$script:S.HotKeysOn = $false; Start-HotKeys; Assert ((Get-HotKeyText 1) -eq '') 'shortcuts off: none'
$script:S.HotKeysOn = $true; $script:S.HotKeyBreak = 'Ctrl+Alt+B'; Start-HotKeys
Assert ($null -eq [SubNative]::ComboTypes(8, 0x42) -and $null -eq [SubNative]::ComboTypes(2, 0x42)) 'Windows-key and Ctrl shortcuts never type a letter'
$hk = [HotKeys]::new(); $okB = $hk.Add(901, 3, [System.Windows.Forms.Keys]::F13); $hk.Dispose()
Assert $okB 'a shortcut can be registered with Windows and released again'

# less motion: follows Windows until you choose
$script:S.ReducedMotion = 'auto'; $script:FakeAnimOff = $false; Assert (-not (Test-ReducedMotion) -and (Get-SlidePx) -gt 0) 'animations on in Windows: full motion'
$script:FakeAnimOff = $true; Assert ((Test-ReducedMotion) -and (Get-SlidePx) -eq 0) 'animations off in Windows: less motion, windows appear without sliding'
$script:S.ReducedMotion = 'off'; Assert (-not (Test-ReducedMotion)) 'your own choice wins over Windows'
$script:S.ReducedMotion = 'on'; $script:FakeAnimOff = $false; Assert (Test-ReducedMotion) 'less motion when you ask for it'
$script:S.ReducedMotion = 'auto'
Assert ([SubNative]::AnimationsOn() -is [bool]) "Windows' animation setting can be read"

# eye breaks: off by default; every 20 minutes, never near a stand-up or on a call
Assert (-not $script:S.EyeBreaksOn) 'eye breaks are off until you turn them on'
$script:S.EyeBreaksOn = $true; $script:S.EyeMinutes = 20; $script:S.IntervalMinutes = 60; $script:S.WarnSeconds = 30; $script:FakeBusy = ''; $script:FakeIdle = 0
$script:Phase = 'Sitting'; Reset-Cycle; $script:LastToast = ''; $eyeBefore = [int](Get-TodayStats).Eye
$script:EyeSat = 1195; Step-Tick 3; Assert ($script:LastToast -eq '') 'not before 20 minutes'
Step-Tick 3; Assert ($script:LastToast -eq 'Rest your eyes' -and (Get-TodayStats).Eye -eq $eyeBefore + 1) 'after 20 minutes: rest your eyes (and it is counted)'
$script:LastToast = ''; $script:EyeSat = 1199; $script:FakeBusy = 'call:Zoom'; Step-Tick 3; Assert ($script:LastToast -eq '') 'not on a call'
$script:FakeBusy = ''; $script:EyeSat = 1199; $script:SatSeconds = 3600 - 100; Step-Tick 3; Assert ($script:LastToast -ne 'Rest your eyes') 'not just before a stand-up break'
$script:S.EyeBreaksOn = $false; Reset-Cycle; Assert ($script:EyeSat -eq 0) 'a stand-up break starts the eye count again'
$script:S.IntervalMinutes = 30; Reset-Cycle

# standing desk: sit, then stand, then sit; standing isn't counted as sitting
$script:S.StandingDeskOn = $true; $script:S.DeskSitMinutes = 45; $script:S.DeskStandMinutes = 15; $script:S.IntervalMinutes = 120; $script:S.TipsOn = $false
$script:Phase = 'Sitting'; Reset-Cycle; Set-Posture 'sit'; $script:LastToast = ''; $script:FakeBusy = ''; $script:FakeIdle = 0
$script:PostureSec = 45 * 60 - 2; Step-Tick 3
Assert ($script:LastToast -eq 'Time to stand' -and $script:Posture -eq 'stand') 'after 45 minutes sitting: time to stand'
$satBefore = [double](Get-TodayStats).Sat; Step-Tick 10
Assert ([double](Get-TodayStats).Sat -eq $satBefore) 'time standing is not counted as sitting'
$script:LastToast = ''; $script:PostureSec = 15 * 60 - 2; $script:SatSeconds = 120 * 60 - 60; Step-Tick 3
Assert ($script:Posture -eq 'stand' -and $script:LastToast -ne 'Time to sit for a while') 'the switch waits when a stand-up break is close'
$script:SatSeconds = 100; Step-Tick 2; Assert ($script:LastToast -eq 'Time to sit for a while' -and $script:Posture -eq 'sit') 'after 15 minutes standing: time to sit'
Update-Tray -Menu; Assert ($script:MiPosture.Available -and $script:MiPosture.Text -like 'Sitting now*') 'the tray menu shows sitting or standing, and can change it'
$script:S.StandingDeskOn = $false; Update-Tray -Menu; Assert (-not $script:MiPosture.Available) 'standing desk off: no menu item'

# Windows' Do not disturb: no tips or small notes, breaks still come
Assert ($script:S.RespectDnd -and ([SubNative]::DoNotDisturb() -is [bool])) "Do not disturb is respected by default, and Windows' setting can be read"
$script:FakeDnd = $true; $script:S.TipsOn = $true; $script:S.IntervalMinutes = 4; $script:S.WarnSeconds = 30; $script:FakeBusy = ''; $script:FakeIdle = 0
$script:Phase = 'Sitting'; Reset-Cycle; $script:LastToast = ''; $script:SatSeconds = 125; Step-Tick 2
Assert ($script:LastToast -eq '' -and -not $script:TipShown) 'no health tip during Do not disturb'
$script:S.EyeBreaksOn = $true; $script:EyeSat = 1300; Step-Tick; Assert ($script:LastToast -eq '') 'no eye-break note during Do not disturb'; $script:S.EyeBreaksOn = $false
$keep2 = $script:Stats; $script:Stats = @{}; $d9 = Get-StatDay (Get-Date).ToString('yyyy-MM-dd'); $d9.Sat = 600
Test-EndOfDay; Assert ($script:LastToast -eq '' -and $d9.Wrapped -eq 0) 'the end-of-day note waits until Do not disturb is off'
$script:FakeDnd = $false; Test-EndOfDay; Assert ($d9.Wrapped -eq 1) '...then it comes'; $script:Stats = $keep2
$script:FakeDnd = $true; $script:SatSeconds = 4 * 60 - 1; Step-Tick 2; Assert ($script:Phase -eq 'Break') 'stand-up breaks still come during Do not disturb'
Invoke-Skip; $script:FakeDnd = $false; $script:S.RespectDnd = $false; $script:FakeDnd = $true; Assert (-not (Test-QuietNow)) 'can be turned off'
$script:FakeDnd = $false; $script:S.RespectDnd = $true; $script:S.IntervalMinutes = 30; $script:SessionsSinceLong = 0; Reset-Cycle
$script:S.IntervalMinutes = 30; Reset-Cycle

# updates: reading GitHub's answer about the latest release
Assert ($TinopVersion -match '^\d+\.\d+\.\d+$') 'Tinop has a version number'
Assert ($script:S.UpdateCheck) 'the daily update check is on by default'
$rel = { param($tag, $url = 'https://github.com/me/tinop/releases/tag/v9.9.9', $pre = $false) (@{ tag_name = $tag; html_url = $url; name = "Tinop $tag"; draft = $false; prerelease = $pre } | ConvertTo-Json) }
$u = Read-ReleaseInfo (& $rel 'v1.2.0') '1.0.0' 'me/tinop'
Assert ($u.Version -eq '1.2.0' -and $u.Url -eq 'https://github.com/me/tinop/releases/tag/v9.9.9') 'a newer release is found'
Assert (-not (Read-ReleaseInfo (& $rel 'v1.0.0') '1.0.0' 'me/tinop') -and -not (Read-ReleaseInfo (& $rel '0.9.5') '1.0.0' 'me/tinop')) 'the same or an older release is not an update'
Assert ((Read-ReleaseInfo (& $rel '1.0.10') '1.0.9' 'me/tinop').Version -eq '1.0.10') 'versions compare as numbers (1.0.10 is newer than 1.0.9)'
Assert (-not (Read-ReleaseInfo (& $rel 'v2.0.0' -pre $true) '1.0.0' 'me/tinop')) 'preview releases are ignored'
Assert (-not (Read-ReleaseInfo (& $rel 'latest-build') '1.0.0' 'me/tinop')) 'a tag that is not a version is ignored'
$u = Read-ReleaseInfo (& $rel 'v2.0.0' 'https://evil.example/TinopSetup.exe') '1.0.0' 'me/tinop'
Assert ($u.Url -eq 'https://github.com/me/tinop/releases/latest') "a link outside the repository's own page is never opened"
Assert (-not (Test-UpdatesSetUp) -or $UpdateRepo -match '/') 'the update check is only on with a repository set'

# safe files: a power cut, a crash or a damaged file doesn't lose your history, settings or routines
$keepStats = $script:Stats; $keepSet = $script:S; $keepSpot = $script:WarnSpot
$dayWith = { param([int]$done) $d = New-StatDay; $d.Done = $done; $d }
$zeros = { param([string]$p) [IO.File]::WriteAllBytes($p, [byte[]]::new(400)) }      # what a power cut leaves of a file being written
$fresh = { param([string]$name) Get-ChildItem $DataDir -Filter "$name*" -File | Remove-Item -Force; if (Test-Path $BackupDir) { Get-ChildItem $BackupDir -Filter "$name*" | Remove-Item -Force }; $script:FileNotes.Clear() }
$damaged = Join-Path $DataDir 'stats.damaged.json'
& $fresh 'stats'
Assert ((Read-Stats).Count -eq 0 -and $script:FileNotes.Count -eq 0) 'nothing saved yet is not a problem'
$script:Stats = @{ '2026-12-01' = (& $dayWith 5) }; Save-Stats
$script:Stats['2026-12-02'] = & $dayWith 3; Save-Stats
Assert ((Read-Stats).Count -eq 2 -and $script:FileNotes.Count -eq 0) 'history saved and read back'
& $zeros $StatsPath; $back = Read-Stats
Assert ($back.Count -ge 1 -and $back['2026-12-01'].Done -eq 5) 'a history file full of zeros (a power cut): the copy from just before is used'
Assert ((Test-Path $damaged) -and (Get-Item $damaged).Length -eq 400) 'and the damaged file is kept'
Assert ((Test-Path $StatsPath) -and [IO.File]::ReadAllText($StatsPath) -like '*2026-12-01*') 'and the good copy is in its place again'
Assert ($script:FileNotes.Count -eq 1 -and $script:FileNotes[0].Title -eq 'Your break history is safe') 'and Tinop will say so'
$script:Stats = $back; Save-Stats; & $zeros $StatsPath
Assert ((Read-Stats)['2026-12-01'].Done -eq 5) 'the first save after that does not spoil the good copy'
foreach ($bad in @(@('an empty file', ''), @('a file cut off half-way', '{"2026-12-01":{"Done":5,'), @('a file with something else in it', '"hello"'))) {
    & $fresh 'stats'; $script:Stats = @{ '2026-12-01' = (& $dayWith 5) }; Save-Stats; Save-Stats
    [IO.File]::WriteAllText($StatsPath, $bad[1]); Assert ((Read-Stats)['2026-12-01'].Done -eq 5 -and $script:FileNotes.Count -eq 1) "$($bad[0]) counts as damaged too"
}
& $zeros $StatsPath; & $zeros "$StatsPath.bak"
Assert ((Read-Stats)['2026-12-01'].Done -eq 5) 'with that copy damaged as well, the daily copy is used'
Get-ChildItem $BackupDir -Filter 'stats*' | Remove-Item -Force; & $zeros $StatsPath; & $zeros "$StatsPath.bak"; $script:FileNotes.Clear()
Assert ((Read-Stats).Count -eq 0 -and $script:FileNotes[0].Title -eq "Your break history couldn't be read" -and (Test-Path $damaged)) 'nothing left to use: Tinop says so and keeps the damaged file'
& $fresh 'stats'; $script:Stats = @{ '2026-12-01' = (& $dayWith 5) }; Save-Stats
[void](New-Item -ItemType Directory -Force $BackupDir); foreach ($i in 1..9) { [IO.File]::WriteAllText((Join-Path $BackupDir "stats-2026-11-0$i.json"), '{}') }
Save-Stats; Save-Stats; $kept = @(Get-ChildItem $BackupDir -Filter 'stats-*.json' | Sort-Object Name | ForEach-Object { $_.Name })
Assert ($kept.Count -eq 7 -and $kept[0] -eq 'stats-2026-11-04.json' -and $kept[6] -eq "stats-$((Get-Date).ToString('yyyy-MM-dd')).json") 'one copy a day, the last 7 kept'
& $fresh 'stats'; $script:Stats = @{ '2026-12-01' = (& $dayWith 5) }; Save-Stats; $script:Stats['2026-12-02'] = & $dayWith 3; Save-Stats
$lock = [IO.File]::Open($StatsPath, 'Open', 'ReadWrite', 'None')
$back = Read-Stats; $lock.Dispose()
Assert ($back['2026-12-01'].Done -eq 5 -and -not (Test-Path $damaged) -and (Read-Stats).Count -eq 2) 'a file another program is holding is not taken for a damaged one'
Remove-Item $StatsPath; $script:FileNotes.Clear()
Assert ((Read-Stats)['2026-12-01'].Done -eq 5 -and $script:FileNotes.Count -eq 0) 'stopped in the middle of saving: the version before it is used'
Save-Stats; Move-Item $StatsPath "$StatsPath.new"; Assert ((Read-Stats).Count -eq 2) 'or the new one, when that was already complete'
& $fresh 'stats'; [IO.File]::WriteAllText($StatsPath, '{"2026-12-01":{"Done":5},"2026-12-02":{"Done":"lots"},"2026-12-03":{"Done":4}}')
$back = Read-Stats; Assert ($back['2026-12-01'].Done -eq 5 -and $back['2026-12-03'].Done -eq 4) 'one unreadable day does not lose the others'
& $fresh 'stats'
# settings, the same way
& $fresh 'settings'; $script:S = Read-Settings
Assert (-not $script:SettingsFound -and $script:S.IntervalMinutes -eq 30) 'no settings yet: a first run, with the usual ones'
$script:S.DailyGoal = 5; $script:S.CalendarUrl = 'https://example.com/a.ics'; [void](Save-MyRoutine 'Exam week' 40 5 $true 3 15); Save-Settings
& $zeros $SettingsPath; $s3 = Read-Settings
Assert ($script:SettingsFound -and $s3.DailyGoal -eq 5 -and $s3.CalendarUrl -eq 'https://example.com/a.ics' -and @($s3.MyRoutines)[0].Name -eq 'Exam week') 'damaged settings: your goal, calendar link and routines come back'
Assert ($script:FileNotes[0].Title -eq 'Your settings are safe') 'and Tinop will say so'
& $fresh 'settings'; & $zeros $SettingsPath; $s3 = Read-Settings
Assert ($script:SettingsFound -and $s3.IntervalMinutes -eq 30 -and $script:FileNotes[0].Title -eq "Your settings couldn't be read") 'settings that cannot be rescued: the usual ones, said plainly, and not taken for a first run'
[IO.File]::WriteAllText($SettingsPath, '{"IntervalMinutes":"soon","BreakMinutes":3,"Sound":"no","DailyGoal":"6","ActiveStart":null,"TickStyle":["x"],"MyRoutines":[{"Name":"Good","Interval":40,"Break":5,"LongOn":true,"LongEvery":3,"LongMin":15},{"Name":"Broken","Interval":"x"}]}')
$s3 = Read-Settings
Assert ($s3.IntervalMinutes -eq 30 -and $s3.BreakMinutes -eq 3 -and $s3.Sound -eq $true -and $s3.DailyGoal -eq 6 -and $s3.ActiveStart -eq '07:00' -and $s3.TickStyle -eq 'clock') 'a setting with a value that makes no sense goes back to the usual one; the others stay'
Assert (@($s3.MyRoutines).Count -eq 1 -and @($s3.MyRoutines)[0].Name -eq 'Good') 'and so does a routine'
# what Tinop was doing (turned off until..., where the heads-up was dragged to)
& $fresh 'state'; $script:WarnSpot = @{ H = 'L'; X = 12; V = 'T'; Y = 34 }; $script:PausedUntil = (Get-Date).AddHours(3); Save-State
$script:PausedUntil = $null; $script:WarnSpot = $null; Read-State
Assert ($script:PausedUntil -gt (Get-Date).AddHours(2) -and $script:WarnSpot.X -eq 12) 'turned off until a time, and the heads-up''s place, are remembered'
$script:PausedUntil = $null; Save-State; & $zeros $StatePath; $script:WarnSpot = $null; Read-State
Assert ($script:WarnSpot.X -eq 12 -and -not $script:PausedUntil) 'if that file is damaged: the place comes back, an old "turned off" does not'
# the note when Tinop starts
$script:FileNotes.Clear(); Assert ((Get-StartNote).Title -eq 'Tinop is on') 'normally: Tinop is on'
[void]$script:FileNotes.Add(@{ Title = 'Your break history is safe'; Text = 'It is.' }); $sn = Get-StartNote
Assert ($sn.Title -eq 'Your break history is safe' -and $sn.Text -like 'It is.*30 min*') 'after a rescue: that comes first, and Tinop still says when it will remind you'
[void]$script:FileNotes.Add(@{ Title = 'Your settings are safe'; Text = 'They are.' }); $sn = Get-StartNote
Assert ($sn.Title -eq 'Your break history is safe' -and $sn.Text -like 'It is. Your settings are safe. They are. Next*') 'both at once: one note'
$script:FileNotes.Clear(); $script:PausedUntil = (Get-Date).AddMinutes(30); Assert ((Get-StartNote).Title -like 'Tinop is off until*') 'turned off: says until when'
$script:PausedUntil = $null; $script:S = $keepSet; $script:Stats = $keepStats; $script:WarnSpot = $keepSpot; & $fresh 'settings'; & $fresh 'state'; Save-Stats; Save-Settings

# when something goes wrong: it is written down, and Tinop carries on
$logText = { if (Test-Path $LogPath) { [IO.File]::ReadAllText($LogPath) } else { '' } }
if (Test-Path $LogPath) { Remove-Item $LogPath }; $script:LogSeen = @{}
foreach ($i in 1..50) { Write-Log 'the same thing' }; Write-Log 'another thing'
Assert (@(Get-Content $LogPath).Count -eq 2) 'an error that comes every second is not written every second'
$script:LogSeen['the same thing'].At = [DateTime]::UtcNow.AddSeconds(-61); Write-Log 'the same thing'
Assert (@(Get-Content $LogPath)[-1] -like '*the same thing (and 49 more times in between)') 'but once a minute, with how often it came'
[IO.File]::WriteAllText($LogPath, ('x' * 210KB)); Write-Log 'a long time later'
Assert ((Get-Item $LogPath).Length -lt 1KB -and (Get-Item (Join-Path $DataDir 'error.old.log')).Length -gt 200KB) 'the log starts a new page before it gets big'
$rd = [IO.FileStream]::new($LogPath, 'Open', 'Read', 'ReadWrite, Delete'); Write-Log 'while the log is open somewhere'; $rd.Dispose()
Assert ((& $logText) -like '*while the log is open somewhere*') 'a line is not lost because something else is reading the log'
Add-Type -AssemblyName WindowsBase; Start-ErrorHandling
$script:ErrorToldAt = [DateTime]::MinValue; $script:ErrorTimes = @(); $script:LastToast = ''; $script:Phase = 'Sitting'; Reset-Cycle; $script:SatSeconds = 500
$ctl = [System.Windows.Forms.Control]::new(); $null = $ctl.Handle
[void]$ctl.BeginInvoke([System.Windows.Forms.MethodInvoker] { throw 'a broken button' }); [System.Windows.Forms.Application]::DoEvents()
Assert ((& $logText) -like '*unexpected error*a broken button*') 'an error in a window is written down, and Tinop is still here'
Assert ($script:LastToast -eq 'Tinop hit a problem and carried on' -and $script:SatSeconds -eq 500) 'it says so, and the timer keeps its place'
$script:LastToast = ''
[void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Normal, [Action] { throw 'a broken drawing' }); [System.Windows.Forms.Application]::DoEvents()
Assert ((& $logText) -like '*unexpected error*a broken drawing*') 'the same for an error on the break screen (this used to close Tinop)'
Assert ($script:LastToast -eq '') 'you are told at most once an hour'
$ctl.Dispose()
# during a break: never stuck behind a broken break screen
$done = [int](Get-TodayStats).Done; $skip = [int](Get-TodayStats).Skipped
$script:ErrorTimes = @(); $script:RestartWanted = $false; Start-Break; Invoke-UnexpectedError ([Exception]::new('one')) 'the break screen'
Assert ($script:Phase -eq 'Break') 'one error does not end a break'
Invoke-UnexpectedError ([Exception]::new('two')) 'the break screen'; Invoke-UnexpectedError ([Exception]::new('three')) 'the break screen'
Assert ($script:Phase -eq 'Sitting' -and -not $script:BreakActive) 'errors one after another close the break screen'
Assert ([int](Get-TodayStats).Done -eq $done -and [int](Get-TodayStats).Skipped -eq $skip -and $script:RestartWanted) 'that break counts as neither done nor skipped, and Tinop starts afresh'
$script:RestartWanted = $false; $script:ErrorTimes = @(); foreach ($i in 1..5) { Invoke-UnexpectedError ([Exception]::new("e$i")) 'a window' }; Assert ($script:Phase -eq 'Sitting' -and -not $script:RestartWanted) 'outside a break a few of them are only written down'
foreach ($i in 1..15) { Invoke-UnexpectedError ([Exception]::new('e')) 'the timer' }; Assert $script:RestartWanted 'but when they keep coming, Tinop starts afresh too'
Reset-Cycle; Start-Break; $done = [int](Get-TodayStats).Done; $script:BreakUI = @{}; $script:BreakLeft = 0
foreach ($i in 1..3) { try { Step-Tick } catch {} }
Assert ([int](Get-TodayStats).Done -eq $done + 1) 'a break that finishes behind a broken screen counts once, not every second'
$script:BreakUI = $null; $script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick; Assert ($script:Phase -eq 'Sitting') 'and ends as usual'
$script:ToastForm = [System.Windows.Forms.Form]::new(); $script:ToastHideAt = [DateTime]::UtcNow.AddSeconds(-10); Step-Tick; Assert ($null -eq $script:ToastForm) 'a note that got stuck is closed'
$script:Phase = 'Sitting'; $script:BreakActive = $true; $script:BreakFadeOutAt = [DateTime]::UtcNow.AddSeconds(-5); Step-Tick
Assert (-not $script:BreakActive -and -not $script:BreakFadeOutAt) 'a break screen that got stuck while fading out is closed'
# if it really cannot go on, it starts itself again - but not forever
$keepTimes = $env:TINOP_RESTARTS; $env:TINOP_RESTARTS = ''
Assert ((Test-MayRestart) -and (Test-MayRestart) -and (Test-MayRestart) -and -not (Test-MayRestart)) 'at most 3 times in an hour'
$old = [DateTime]::UtcNow.AddHours(-2).Ticks; $env:TINOP_RESTARTS = "$old,$old,$old"; Assert (Test-MayRestart) 'restarts from longer ago do not count'
$now = [DateTime]::UtcNow.Ticks; $env:TINOP_RESTARTS = "$now,$now,$now"      # (so that it doesn't really start again here)
foreach ($v in 'SettingsOpen', 'MusicSettingsOpen') { $script:RestartWanted = $true; Set-Variable $v $true -Scope Script; Invoke-RestartWhenWanted; Assert $script:RestartWanted "not while you are changing something ($v)"; Set-Variable $v $false -Scope Script }
$script:RestartWanted = $true; Invoke-RestartWhenWanted; Assert (-not $script:RestartWanted) 'but as soon as that is over'
$env:TINOP_RESTARTS = $keepTimes
$script:Restarted = $true; Assert ((Get-StartNote).Title -eq 'Tinop had a problem and started again') 'and it says that it did'; $script:Restarted = $false
# Windows shutting down or signing out: the last minutes are saved first
Start-SessionWatch; $keepStats = $script:Stats; $script:Stats = @{}; (Get-StatDay (Get-Date).ToString('yyyy-MM-dd')).Sat = 42
$tell = { param([int]$msg, [int]$w) $a = [object[]]@([System.Windows.Forms.Message]::Create($script:SessionEnd.Handle, $msg, [IntPtr]$w, [IntPtr]::Zero)); [void][SessionEnd].GetMethod('WndProc', [Reflection.BindingFlags]'NonPublic, Instance').Invoke($script:SessionEnd, $a); [int]$a[0].Result }
Assert ((& $tell 0x11 0) -eq 1 -and (Read-Stats)[(Get-Date).ToString('yyyy-MM-dd')].Sat -eq 42) 'Windows asks whether it may shut down: Tinop saves and says yes'
Assert (-not $script:CloseReason) '(that can still be called off)'
[void](& $tell 0x16 1); Assert ($script:CloseReason -like 'Windows*' -and (& $logText) -like '*closed: Windows*') 'and when it really does, the log says why Tinop closed'
$script:SessionEnd.DestroyHandle(); $script:CloseReason = ''; $script:RestartWanted = $false; $script:Stats = $keepStats; Save-Stats; $script:ErrorTimes = @(); Reset-Cycle

# the starter, Tinop.vbs: started by a 32-bit program (the setup file is one), Tinop still runs in 64-bit PowerShell. In a
# 32-bit one Windows gives out the wrong "Program Files" folder, and Tinop wouldn't find your music app.
if (Test-Path "$env:SystemRoot\SysWOW64\wscript.exe") {      # (not there on a 32-bit Windows)
    $ran = foreach ($from in 'System32', 'SysWOW64') {
        $d = Join-Path $DataDir "a & b $from"; [void](New-Item -ItemType Directory $d -Force); Copy-Item $Launcher $d
        [IO.File]::WriteAllText("$d\Tinop.ps1", '[IO.File]::WriteAllText("$PSScriptRoot\bits.tmp", [IntPtr]::Size * 8); Rename-Item "$PSScriptRoot\bits.tmp" bits.txt')
        Start-Process "$env:SystemRoot\$from\wscript.exe" "`"$d\Tinop.vbs`""; "$d\bits.txt"
    }
    $is = foreach ($f in $ran) { for ($i = 0; $i -lt 300 -and -not (Test-Path $f); $i++) { Start-Sleep -Milliseconds 100 }; if (Test-Path $f) { [IO.File]::ReadAllText($f) } else { 'not started' } }
    Assert (($is -join ', ') -eq '64, 64') "Tinop runs in 64-bit PowerShell, also when a 32-bit program starts it ($($is -join ', '))"
}

# the PC's clock put back (by hand, or by Windows): nothing waits until it has caught up again
$usual = { foreach ($dk in @($script:Defaults.Keys)) { $script:S[$dk] = $script:Defaults[$dk] }; $script:FakeIdle = 0; $script:FakeBusy = ''; $script:FakeDnd = $false; $script:FakeWatching = $false; $script:ThereAt = [DateTime]::MinValue; $script:PausedUntil = $null; $script:Phase = 'Sitting'; Reset-Cycle }
& $usual; $script:SatSeconds = 600; $script:BusyAt = [DateTime]::UtcNow.AddHours(1); $script:CalFetchedAt = [DateTime]::UtcNow.AddMinutes(55); $script:DndAt = [DateTime]::MinValue
$script:LastTick = [DateTime]::UtcNow.AddHours(1); Invoke-Tick      # the tick before was at 3:00, now it is 2:00
Assert ([Math]::Abs($script:SatSeconds - 601) -lt 0.1) 'an hour back: the next break is not an hour later'
Assert ($script:BusyAt -le [DateTime]::UtcNow.AddSeconds(2) -and ([DateTime]::UtcNow - $script:CalFetchedAt).TotalMinutes -gt 4) 'calls, your calendar and the rest are looked at as often as before'
Start-Break; $script:BreakLeft = 0; Step-Tick; $script:BreakDoneAt = $script:BreakDoneAt.AddHours(1).AddSeconds(-5)
$script:LastTick = [DateTime]::UtcNow.AddHours(1); Invoke-Tick; Assert ($script:Phase -eq 'Sitting') 'the "Nice work!" screen still closes after 4 seconds'

# watching a video in an ordinary window: you are still there, even without touching anything
& $usual; $script:SatSeconds = 600; $script:FakeIdle = 900; $script:FakeWatching = $true; Step-Tick
Assert ([Math]::Abs($script:SatSeconds - 601) -lt 0.1) 'not touching the mouse during a video is not getting up'
$script:SatSeconds = 30 * 60 - 1; Step-Tick; Assert ($script:Phase -eq 'Break') 'and the break comes on time'; Invoke-Skip
$script:ThereAt = $script:ThereAt.AddMinutes(-5); $script:SatSeconds = 600; $script:FakeIdle = 2.5 * 3600; Step-Tick; Assert ($script:SatSeconds -eq 0) 'after 2 hours without a touch, nobody is likely to be watching'
$script:SatSeconds = 600; $script:FakeIdle = 900; $script:FakeWatching = $false; Step-Tick; Assert ($script:SatSeconds -eq 0) 'no video: you were away, as before'
# it ends (or the others hang up) and you still haven't touched anything: you were there until then
& $usual; $script:SatSeconds = 600; $script:SessionsSinceLong = 2; $script:FakeIdle = 900; $script:FakeWatching = $true; Step-Tick; $script:FakeWatching = $false; Step-Tick
Assert ([Math]::Abs($script:SatSeconds - 602) -lt 0.1 -and $script:SessionsSinceLong -eq 2) "a video that ends was not time away ($($script:SatSeconds) s, $($script:SessionsSinceLong) breaks)"
$script:FakeBusy = 'call:Zoom'; Step-Tick; $script:FakeBusy = ''; Step-Tick; Assert ([Math]::Abs($script:SatSeconds - 604) -lt 0.1) 'nor was a call'
$script:FakeIdle = 90; $script:FakeWatching = $true; Step-Tick; $script:FakeWatching = $false; $script:FakeIdle = 310; Step-Tick; Assert ([Math]::Abs($script:SatSeconds - 606) -lt 0.1) 'nor a video shorter than the time that counts as away'
$script:ThereAt = $script:ThereAt.AddMinutes(-5); $script:FakeIdle = 1200; Step-Tick
Assert ($script:SatSeconds -eq 0 -and $script:SessionsSinceLong -eq 2) "five minutes after it you were away for five minutes, not for all of it ($($script:SatSeconds) s, $($script:SessionsSinceLong) breaks)"
$player = { param([string]$id, [string]$type, [string]$st) $o = [pscustomobject]@{ SourceAppUserModelId = $id; T = $type; St = $st }; $o | Add-Member ScriptMethod GetPlaybackInfo { [pscustomobject]@{ PlaybackType = $this.T; PlaybackStatus = $this.St } }; $o }
Assert (Test-VideoPlaying @((& $player 'Spotify.exe' 'Music' 'Playing'), (& $player 'chrome' 'Music' 'Playing'))) 'a video in a browser tab counts'
Assert (-not (Test-VideoPlaying @((& $player 'Spotify.exe' 'Music' 'Playing'), (& $player 'chrome' 'Music' 'Paused')))) 'music does not, and a paused video does not'
$script:FocusMusicIds = @{ chrome = $true }; Assert (-not (Test-VideoPlaying @(& $player 'chrome' 'Music' 'Playing'))) 'nor does your focus music, when it is a YouTube link that plays in a browser tab'; $script:FocusMusicIds = @{}
Assert ([SubNative]::ScreenKeptOn() -is [bool]) 'whether something keeps the screen on can be read from Windows'

# Do not disturb: notes that come by themselves stay away; what matters waits
& $usual; $script:FakeDnd = $true; $script:LastToast = ''; $script:PausedUntil = (Get-Date).AddSeconds(40); $script:PauseWarned = $false; Step-Tick
Assert ($script:LastToast -eq '') 'no "turns back on in 1 minute"'
$script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick; Assert ($script:LastToast -eq '' -and -not $script:PausedUntil) 'it turns back on quietly'
Clear-Pause; Assert ($script:LastToast -eq 'Tinop is back on') 'turning it on yourself is still confirmed'; $script:LastToast = ''
Show-MusicNote @{ Why = 'start' } 'Focus music is open' 'x' 5; Assert ($script:LastToast -eq '') 'nothing about music that starts by itself'
Show-MusicNote @{ Why = 'manual' } 'Focus music' 'x' 5; Assert ($script:LastToast -eq 'Focus music') 'only when you asked for it'; $script:LastToast = ''
$script:Update = @{ Version = '9.9.9'; Url = 'x' }; $script:UpdateTold = $null; Show-UpdateNote; Assert ($script:LastToast -eq '') 'a newer Tinop can wait...'
$script:FakeDnd = $false; Show-UpdateNote; Assert ($script:LastToast -like 'Tinop 9.9.9*') '...until you may be disturbed'
$script:LastToast = ''; Show-UpdateNote; Assert ($script:LastToast -eq '') 'and is said once'; $script:Update = $null
$script:FakeWithWindows = $true; Assert ((Get-StartNote).ByItself) '"Tinop is on" when Windows starts comes by itself too'
$script:FakeWithWindows = $false; Assert (-not (Get-StartNote).ByItself) 'but not when you start Tinop yourself'
$keepStats = $script:Stats; $script:Stats = @{}; (Get-StatDay (Get-Date).ToString('yyyy-MM-dd')).Sat = 200; $script:SatSeconds = 100; $script:FakeDnd = $true
$script:S.ActiveHoursOn = $true; $script:S.ActiveStart = (Get-Date).AddHours(-2).ToString('HH:mm'); $script:S.ActiveEnd = (Get-Date).AddMinutes(-1).ToString('HH:mm')
Step-Tick 2; Assert ($script:LastToast -eq '') 'your hours end during Do not disturb: the summary of the day waits...'
$script:FakeDnd = $false; Step-Tick; Assert ($script:LastToast -eq "That's it for today") '...and then comes'; $script:Stats = $keepStats; & $usual

# on a call, presenting or in a full-screen app: the small notes that come by themselves wait too, and so do their sounds
& $usual; $realSfx = ${function:Play-Sfx}; ${function:Play-Sfx} = { param([string]$name) $script:Sounds += "$name " }; $script:Sounds = ''; $script:LastToast = ''
$script:FakeBusy = 'call:Zoom'; $script:PausedUntil = (Get-Date).AddSeconds(50); $script:PauseWarned = $false; Step-Tick
Assert ($script:LastToast -eq '' -and $script:Sounds -eq '') "no 'turns back on in 1 minute' during a call ('$($script:LastToast)', $($script:Sounds))"
$script:FakeBusy = ''; Step-Tick; Assert ($script:LastToast -eq 'Tinop turns back on in 1 minute') 'the call ends in time: then it comes'
$script:PauseWarned = $false; $script:LastToast = ''; $script:PausedUntil = (Get-Date).AddSeconds(8); Step-Tick; Assert ($script:LastToast -eq '') 'but not when only seconds are left: that is no minute'
$script:FakeBusy = 'call:Zoom'; $script:Sounds = ''; $script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick 600
Assert (-not $script:PausedUntil -and $script:SatSeconds -ge 599 -and $script:LastToast -eq '' -and $script:Sounds -eq '') "during a call Tinop turns back on without a word ('$($script:LastToast)', $($script:Sounds))"
$script:FakeBusy = ''; Step-Tick
Assert ($script:LastToast -eq 'Tinop is back on' -and $script:LastToastText -eq 'Next stand-up in 20 min.' -and $script:Sounds -eq 'backon ') "and says so after it, with the time that is left ('$($script:LastToastText)', $($script:Sounds))"
$script:LastToast = ''; Step-Tick 3; Assert ($script:LastToast -eq '') 'once'
& $usual; $script:FakeBusy = 'call:Zoom'; $script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick; $script:SatSeconds = 2400; Step-Tick; $script:FakeBusy = ''; Step-Tick 3
Assert ($script:LastToast -eq '' -and $script:Phase -eq 'Warning') "after a call longer than your interval the heads-up comes, without that note on top ('$($script:LastToast)', $($script:Phase))"
& $usual; $script:FakeBusy = 'call:Zoom'; $script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick; Set-Pause 60; $script:LastToast = ''; $script:FakeBusy = ''; Step-Tick 2; Clear-Pause; $script:LastToast = ''; Step-Tick 2
Assert ($script:LastToast -eq '') 'turned off again during the call, and on by yourself: nothing left over to say'
& $usual; $script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick; Assert ($script:LastToast -eq 'Tinop is back on' -and $script:LastToastText -eq 'Next stand-up in 30 min.') 'no call: said at once, as before'
& $usual; $script:LastToast = ''; $realMeet = ${function:Get-CurrentMeeting}; ${function:Get-CurrentMeeting} = { @{ Title = 'Planning' } }; $script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick 2; ${function:Get-CurrentMeeting} = $realMeet
Assert ($script:LastToast -eq '') 'a meeting in your calendar counts as well'
& $usual; $script:S.HoldWhenBusy = $false; $script:FakeBusy = 'call:Zoom'; $script:PausedUntil = (Get-Date).AddSeconds(-1); Step-Tick; Assert ($script:LastToast -eq 'Tinop is back on') 'unless you told Tinop not to wait for calls'
& $usual; $keepStats = $script:Stats; $script:Stats = @{}; $d9 = Get-StatDay (Get-Date).ToString('yyyy-MM-dd'); $d9.Sat = 485; $script:S.EndOfDayOn = $true; $script:S.EndOfDayHours = 8
$script:LastToast = ''; $script:Sounds = ''; $script:FakeBusy = 'present'; Step-Tick 2; Assert ($script:LastToast -eq '' -and $script:Sounds -eq '' -and $d9.Wrapped -eq 0) "the end-of-day note waits until you are done presenting ('$($script:LastToast)', $($script:Sounds))"
$script:FakeBusy = ''; Step-Tick; Assert ($script:LastToast -like "That's 8h*" -and $script:Sounds -eq 'ding ') '...and then comes'
$d9.Wrapped = 0; $script:LastToast = ''; $script:SatSeconds = 100; $script:FakeBusy = 'fullscreen'; $script:S.ActiveHoursOn = $true; $script:S.ActiveStart = (Get-Date).AddHours(-2).ToString('HH:mm'); $script:S.ActiveEnd = (Get-Date).AddMinutes(-1).ToString('HH:mm')
Step-Tick 2; Assert ($script:LastToast -eq '') 'your hours end during a full-screen film: so does the summary of the day'
$script:FakeBusy = ''; Step-Tick; Assert ($script:LastToast -eq "That's it for today") '...which comes after it'; $script:Stats = $keepStats; & $usual
$script:Update = @{ Version = '9.9.9'; Url = 'x' }; $script:UpdateTold = $null; $script:LastToast = ''; $script:FakeBusy = 'present'; Show-UpdateNote; Assert ($script:LastToast -eq '') 'a newer Tinop does not pop up while you present'
$script:FakeBusy = ''; Show-UpdateNote; Assert ($script:LastToast -like 'Tinop 9.9.9*') 'but after it'; $script:Update = $null; ${function:Play-Sfx} = $realSfx; $script:LastToast = ''; & $usual

# the streak: a day off does not end it
$keepStats = $script:Stats; $script:Stats = @{}
$had = { param([int]$ago, [int]$done, [double]$sat = 300, [int]$skipped = 0) $d = New-StatDay; $d.Done = $done; $d.Sat = $sat; $d.Skipped = $skipped; $script:Stats[(Get-Date).Date.AddDays(-$ago).ToString('yyyy-MM-dd')] = $d }
foreach ($a in 0, 1, 2, 5, 6, 7, 8) { & $had $a 4 }; Assert ((Get-Streak) -eq 7) 'a weekend off: it carries on'
& $had 4 0 10; Assert ((Get-Streak) -eq 7) 'also when you only looked something up on Sunday'
& $had 4 0 200; Assert ((Get-Streak) -eq 3) 'a day at the PC without a single break ends it'
& $had 4 0 10 1; Assert ((Get-Streak) -eq 3) 'and so does a day on which you skipped them all'
$script:Stats = @{}; & $had 0 1; & $had 8 1; Assert ((Get-Streak) -eq 2) 'a week off is fine too'
$script:Stats = @{}; & $had 0 1; & $had 9 1; Assert ((Get-Streak) -eq 1) 'longer than that starts a new one'
$script:Stats = $keepStats

# a break screen that can't open: a plain one takes over, and what you never saw doesn't count
& $usual; $done = [int](Get-TodayStats).Done; $press = { param($b) [void][System.Windows.Forms.Button].GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic, Instance').Invoke($b, @([EventArgs]::Empty)) }
$p = New-PlainBreak ([System.Drawing.Rectangle]::new(0, 0, 1280, 800)) @{ T = 'Walk to the window and back' }
Assert ($p.Title.Text -eq 'Time ketch, Tinop!' -and $p.Text.Text -eq 'Walk to the window and back') 'the plain break screen says what to do'
Start-Break; $script:BreakPlain = $p; $script:FakeIdle = 10; Step-Tick 5; Assert ($p.Clock.Text -eq (Format-Clock $script:BreakLeft) -and $p.Snooze.Text -like 'Snooze 5 min*') 'counts down, and offers a snooze'
$script:FakeIdle = 0; Step-Tick; Assert ($p.Status.Text -like 'Timer paused*') 'and says why it stands still when you work on'; $script:FakeIdle = 10; Step-Tick; Assert ($p.Status.Text -like 'Good.*') 'or that it runs'
$script:RestartWanted = $true; Invoke-RestartWhenWanted; Assert $script:RestartWanted 'starting afresh waits until the break is over'; $script:RestartWanted = $false; $script:RestartNow = $false
$script:BreakLeft = 0; Step-Tick; Assert ($p.Title.Text -eq 'Nice work!' -and -not $p.Buttons.Enabled -and [int](Get-TodayStats).Done -eq $done + 1) 'and finishes like the real one'
$script:BreakDoneAt = [DateTime]::UtcNow.AddSeconds(-1); Step-Tick; Assert ($script:Phase -eq 'Sitting' -and -not $script:BreakPlain) 'then it is gone'
Start-Break; $script:BreakPlain = New-PlainBreak ([System.Drawing.Rectangle]::new(0, 0, 1280, 800)) @{ T = 'x' }; & $press $script:BreakPlain.Skip; Assert ($script:Phase -eq 'Sitting') 'its Skip button works'
Start-Break; $script:BreakPlain = New-PlainBreak ([System.Drawing.Rectangle]::new(0, 0, 1280, 800)) @{ T = 'x' }; & $press $script:BreakPlain.Snooze; Assert ($script:Phase -eq 'Sitting' -and $script:SnoozesUsed -eq 1) 'and so does Snooze'
$real = ${function:Open-BreakScreens}; ${function:Open-BreakScreens} = { $false }; Reset-Cycle; $done = [int](Get-TodayStats).Done; Start-Break; ${function:Open-BreakScreens} = $real
Assert ($script:Phase -eq 'Sitting' -and -not $script:BreakActive -and [int](Get-TodayStats).Done -eq $done -and $script:LastToast -eq 'Time to stand up') 'no screen at all: a note instead, and it does not count as a break'
# the animated one can't open, not even after Tinop started afresh to cure that: then it doesn't start afresh after every break
$fakes = @{ 'New-BreakWindow' = { throw 'test: it cannot open' }; 'New-PlainBreak' = { throw 'test: no plain one here' }; 'New-DimScreen' = { [pscustomobject]@{ Controls = [System.Collections.ArrayList]@() } | Add-Member ScriptMethod Show {} -PassThru } }
$real = @{}; foreach ($n in $fakes.Keys) { $real[$n] = (Get-Item "function:$n").ScriptBlock; Set-Item "function:script:$n" $fakes[$n] }
$wants = foreach ($again in $false, $true) {
    $script:BreakForms = [System.Collections.ArrayList]::new(); $script:BreakMirrors = [System.Collections.ArrayList]::new(); $script:BreakUI = $null; $script:RestartWanted = $false; $script:Restarted = $again
    try { $script:Headless = $false; [void](Open-BreakScreens ([System.Drawing.Color]::White) @{ T = 'x' }) } finally { $script:Headless = $true }
    $script:RestartWanted
}
foreach ($n in $real.Keys) { Set-Item "function:script:$n" $real[$n] }; $script:BreakForms = $null; $script:BreakMirrors = $null; $script:Restarted = $false
Assert (($wants -join ',') -eq 'True,False') "Tinop starts afresh once to cure it, not after every break ($($wants -join ', '))"
$script:ErrorTimes = @(); $script:RestartWanted = $false; & $usual

# focus music: only your music is started, and an app that opened out of sight starts too
& $usual; $script:FakeBusy = ''
$fakes = @{
    'Get-MediaAlbum' = { param($session) [string]$session.Album }; 'Get-MediaManager' = { $script:FakeMgr }; 'Wait-MediaOp' = { param($op, $kind) }
    'Start-Process' = { $script:Opened++; if ($script:OpensWindow) { $script:FakeWin = 77 } }; 'Test-MusicAppOpen' = { param($target) $target -like '*music.youtube.com*' -and [bool]$script:FakeWin }
    'Resolve-MusicTarget' = { param($target) if ($target -like '*music.youtube.com*') { @{ File = 'x'; Args = 'x' } } else { $target } }
    'Find-MusicWindow' = { $script:FakeWin }; 'Test-MusicWindow' = { param($h) $script:FakeWin -eq $h }; 'Test-MusicOutOfSight' = { param($h) $script:FakeHidden }
    'Show-MusicCorner' = { param($h) $script:Corner = $h; $true }; 'Restore-MusicWindow' = { $script:Corner = 0 }; 'Watch-Music' = { $script:Watched++ }
}
$real = @{}; foreach ($n in $fakes.Keys) { $real[$n] = $(if (Test-Path "function:$n") { (Get-Item "function:$n").ScriptBlock }); Set-Item "function:script:$n" $fakes[$n] }
$pl = {
    param([string]$id, [string]$st = 'Paused', [string]$album = '', [string]$type = 'Music')
    $o = [pscustomobject]@{ SourceAppUserModelId = $id; T = $type; St = $st; Album = $album }
    $o | Add-Member ScriptMethod GetPlaybackInfo { [pscustomobject]@{ PlaybackType = $this.T; PlaybackStatus = $this.St } }
    $o | Add-Member ScriptMethod TryPlayAsync { $script:Pressed += $this.SourceAppUserModelId; $this.St = 'Playing' }; $o
}
$recorder = 'Microsoft.WindowsSoundRecorder_8wekyb3d8bbwe!App'; $ytId = 'Chrome._crx_cinhiknlkffjgod.UserData.Profile3'; $yt = 'https://music.youtube.com/playlist?list=PLx'; $web = 'https://www.youtube.com/playlist?list=PLx'
Assert (-not (Test-MusicPlayer (& $pl $recorder)) -and -not (Test-MusicPlayer (& $pl 'Claude_pzs8sxrjxfjjc!Claude')) -and (Test-MusicPlayer (& $pl 'SomePlayer.exe' 'Paused' 'An album'))) 'a voice recording or a chat is not music, even when Windows calls it that'
# one request from start to finish: $list = the players Windows shows, $n = how many steps of 1.5 s
$go = {
    param([string]$why, [string]$target, $list, [int]$n = 3, [scriptblock]$each = {})
    $script:FakeMgr = [pscustomobject]@{ List = [System.Collections.ArrayList]@($list) }
    $script:FakeMgr | Add-Member ScriptMethod GetSessions { $this.List.ToArray() }; $script:FakeMgr | Add-Member ScriptMethod GetCurrentSession { $this.List | Select-Object -First 1 }
    $script:Pressed = @(); $script:Opened = 0; $script:LastToast = ''; $script:MusicLogLines.Clear()
    $script:Music = @{ Why = $why; Target = $target; Start = 'playlist'; Keyword = $(if ($target -eq $yt) { 'cinhi[a-p]*knlkffjgod' } else { '' }); Tries = 0; Presses = 0; Launched = $false; Before = @() }
    for ($i = 1; $i -le $n -and $script:Music; $i++) { Step-FocusMusic; & $each $i }
}
$ready = $script:MediaReady; $script:MediaReady = $true; $script:FakeWin = 0; $script:FakeHidden = $false; $script:OpensWindow = $true; $script:Corner = 0; $script:MusicPlayer = ''
$script:MusicOpened = $yt; $script:MusicOpenedOn = (Get-Date).Date; $script:FakeWin = 77
& $go 'break' $yt @((& $pl $recorder), (& $pl 'Chrome')) 3; Assert ($script:Pressed.Count -eq 0) "a paused voice recording or video is never started as your music ('$($script:Pressed -join ', ')')"
& $go 'break' $yt @((& $pl $recorder), (& $pl $ytId)) 3; Assert (($script:Pressed -join ',') -eq $ytId) "your music app is carried on with ('$($script:Pressed -join ', ')')"
& $go 'break' $yt @((& $pl 'Chrome' 'Paused' 'Lofi')) 3; Assert (($script:Pressed -join ',') -eq 'Chrome') 'also when it plays in an ordinary tab: it names an album, a video does not'
& $go 'start' '' @((& $pl $recorder), (& $pl 'Chrome'), (& $pl 'Spotify.exe')) 3; Assert (($script:Pressed -join ',') -eq 'Spotify.exe') "nothing chosen: the last music, not a recording or a video ('$($script:Pressed -join ', ')')"
& $go 'start' '' @((& $pl $recorder), (& $pl 'Chrome')) 3; Assert ($script:Pressed.Count -eq 0) 'by itself Tinop never starts a video'
& $go 'manual' '' @((& $pl $recorder), (& $pl 'Chrome')) 3; Assert (($script:Pressed -join ',') -eq 'Chrome') "Play now may, but not a recording ('$($script:Pressed -join ', ')')"
# a link that plays in a browser tab: carried on with there, not opened a second time
$script:FakeWin = 0; $script:MusicOpened = $null; $script:MusicOpenedOn = $null; $script:OpensWindow = $false; $late = & $pl 'MSEdge' 'Playing'
& $go 'start' $web @() 6 { param($i) if ($i -eq 4) { [void]$script:FakeMgr.List.Add($late) } }; $r1 = $script:Opened; $late.St = 'Paused'
& $go 'break' $web @((& $pl $recorder), $late) 3; Assert ($r1 -eq 1 -and $script:Opened -eq 0 -and ($script:Pressed -join ',') -eq 'MSEdge') "a playlist in a browser tab is carried on with there, not opened again ($r1, $($script:Opened), '$($script:Pressed -join ', ')')"
# it starts only after Tinop stopped waiting, because you press play there: Tinop carries on with it, as its note said
$fresh = { $script:MusicOpened = $null; $script:MusicOpenedOn = $null; $script:MusicPlayer = ''; $script:FocusMusicIds = @{}; $script:MediaSeen = @{ MSEdge = 'Playing' } }      # (it was playing when Tinop last looked, days ago)
& $fresh; $tab = & $pl 'MSEdge' 'Playing'; & $go 'start' $web @() 70; $r1 = $script:Opened; Update-MusicPauseState @{ MSEdge = @{ St = 'Playing'; Session = $tab } }; $tab.St = 'Paused'
& $go 'manual' $web @((& $pl $recorder), $tab) 3; Assert ($r1 -eq 1 -and $script:Opened -eq 0 -and ($script:Pressed -join ',') -eq 'MSEdge') "a playlist that starts late in its tab is carried on with too, not opened again ($r1, $($script:Opened), '$($script:Pressed -join ', ')')"
Assert ([bool]$script:FocusMusicIds['MSEdge']) 'and it counts as your music'
& $fresh; & $go 'start' $web @() 70; $script:MusicLateUntil = [DateTime]::UtcNow.AddSeconds(-1); Update-MusicPauseState @{ MSEdge = @{ St = 'Playing'; Session = $tab } }; Assert (-not $script:MusicPlayer) 'a video you play much later does not'
$script:S.FocusMusicOn = $false; $script:Watched = 0; $script:MusicLateUntil = [DateTime]::UtcNow.AddMinutes(1); Step-Tick; $script:MusicLateUntil = [DateTime]::MinValue; Step-Tick
Assert ($script:Watched -eq 1) "Tinop looks out for it even when you only use Play now ($($script:Watched))"
# a video you start in Chrome while Tinop waits for the YouTube Music app is not your music
& $fresh; $script:FakeWin = 0; $script:OpensWindow = $true; $tab = & $pl 'Chrome' 'Playing'; & $go 'start' $yt @() 6 { param($i) if ($i -eq 4) { [void]$script:FakeMgr.List.Add($tab) } }; $tab.St = 'Paused'
& $go 'manual' $yt @($tab) 3; Assert ($script:Pressed.Count -eq 0) "a video you started while Tinop waited for the app is not your music ('$($script:Pressed -join ', ')')"
# the app opens behind the window you're working in: YouTube Music makes no player while it is out of sight
$script:MusicOpened = $null; $script:MusicOpenedOn = $null; $script:OpensWindow = $true; $script:FakeWin = 0; $script:FakeHidden = $true; $script:CornerAt = 0
& $go 'start' $yt @() 12 { param($i) if ($script:Corner -and -not $script:CornerAt) { $script:CornerAt = $i }; if ($script:CornerAt -and $i -eq $script:CornerAt + 3) { [void]$script:FakeMgr.List.Add((& $pl $ytId 'Playing')) } }
Assert ($script:Opened -eq 1 -and $script:CornerAt -ge 3 -and $script:CornerAt -le 6) "opened out of sight: after a few seconds a corner of it shows, so it can start (step $($script:CornerAt))"
Assert ($script:Corner -eq 0 -and -not $script:Music -and @($script:MusicLogLines -match 'playing now').Count -eq 1) 'and once it plays, it is tucked away again'
$script:MusicOpened = $null; $script:FakeWin = 0; $script:CornerAt = 0; $script:FakeBusy = 'fullscreen'
& $go 'start' $yt @() 12 { param($i) if ($script:Corner) { $script:CornerAt = $i } }; Assert ($script:CornerAt -eq 0) 'never on top of a full-screen app'
$script:FakeBusy = ''; $script:MusicOpened = $null; $script:FakeWin = 0; $script:FakeHidden = $false
& $go 'start' $yt @() 12 { param($i) if ($script:Corner) { $script:CornerAt = $i } }; Assert ($script:CornerAt -eq 0) 'a window you can see stays as it is'
# a laptop that has just started is slow: wait 90 seconds, not 30
$script:MusicOpened = $null; $script:FakeWin = 0; & $go 'start' $yt @() 40; Assert ([bool]$script:Music -and -not $script:LastToast) 'after a minute Tinop is still waiting for the app'
& $go 'start' $web @() 70; Assert (-not $script:Music -and $script:LastToast -eq 'Focus music is open') "then it gives up and says so ('$($script:LastToast)')"
$script:MusicOpened = $null; $script:FakeWin = 0; & $go 'start' $yt @() 12 { param($i) if ($i -eq 6) { $script:FakeWin = 0 } }; Assert (-not $script:Music -and -not $script:LastToast) 'you close the app meanwhile: Tinop stops, without a word'
# already open, but it never got to play because nobody saw it
$script:FakeWin = 77; $script:FakeHidden = $true; $script:CornerAt = 0; & $go 'start' $yt @() 20 { param($i) if ($script:Corner -and -not $script:CornerAt) { $script:CornerAt = $i } }
Assert ($script:Opened -eq 0 -and $script:CornerAt -gt 0 -and $script:Corner -eq 0 -and -not $script:Music -and @($script:MusicLogLines -match 'nothing to play').Count -eq 1) "already open out of sight: no second one, but a corner shows for a while ($($script:CornerAt))"
$script:FakeHidden = $false; & $go 'manual' $yt @() 3; Assert ($script:Opened -eq 0 -and -not $script:Music -and $script:LastToast -eq 'Focus music') 'already open in sight with nothing to play: Play now says so'
foreach ($n in $fakes.Keys) { if ($real[$n]) { Set-Item "function:script:$n" $real[$n] } else { Remove-Item "function:$n" -ErrorAction SilentlyContinue } }
$script:MediaReady = $ready; $script:Music = $null; $script:MusicOpened = $null; $script:MusicOpenedOn = $null; $script:MusicPlayer = ''; $script:FocusMusicIds = @{}
# the window itself: a real one, out of sight
Add-Type -Namespace TinopTest -Name Win -MemberDefinition '[StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, R1, B; } [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out R r); public static string At(IntPtr h) { R r; GetWindowRect(h, out r); return r.L + "," + r.T + " " + (r.R1 - r.L) + "x" + (r.B - r.T); } [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int how);'
$cp = [System.Windows.Forms.CreateParams]::new(); $cp.Caption = 'Tinop test'; $cp.X = 300; $cp.Y = 200; $cp.Width = 640; $cp.Height = 400; $cp.Style = 0x00CF0000; $cp.ExStyle = 0x08000080     # (never takes the keyboard, no taskbar button)
$w = [System.Windows.Forms.NativeWindow]::new(); $w.CreateHandle($cp); $h = $w.Handle.ToInt64()
$area = @([System.Windows.Forms.Screen]::AllScreens | Sort-Object { $_.Bounds.Right }, { $_.Bounds.Bottom })[-1].WorkingArea; $front = [SubNative]::GetForegroundWindow()
$hid = Test-MusicOutOfSight $h; $ok = Show-MusicCorner $h; $at = [TinopTest.Win]::At($w.Handle); $same = [SubNative]::GetForegroundWindow() -eq $front
Restore-MusicWindow; $min = [TinopTest.Win]::IsIconic($w.Handle); [void][TinopTest.Win]::ShowWindow($w.Handle, 4); $back = [TinopTest.Win]::At($w.Handle); $w.DestroyHandle()
Assert ($hid -and $ok -and $at -eq "$($area.Right - 12),$($area.Bottom - 12) 640x400") "a window out of sight: 12 pixels of it show, in the corner of the screen ($hid, $ok, $at)"
Assert $same 'without taking the keyboard'
Assert ($min -and $back -eq '300,200 640x400') "then it is minimised, and opens again where it was ($min, $back)"
Assert (-not (Test-MusicWindow $h) -and -not (Show-MusicCorner $h)) 'a window that is gone is left alone'
# the music app hangs while its corner shows: Tinop doesn't hang with it
$far = [hashtable]::Synchronized(@{ H = 0; Hang = $false; Go = [Threading.ManualResetEvent]::new($false); Cp = $cp })
$ps = [powershell]::Create(); [void]$ps.AddScript({ param($far) $w = [System.Windows.Forms.NativeWindow]::new(); $w.CreateHandle($far.Cp); $far.H = $w.Handle.ToInt64()
    while (-not $far.Hang) { [System.Windows.Forms.Application]::DoEvents(); [Threading.Thread]::Sleep(10) }; $far.Hung = $true; [void]$far.Go.WaitOne(5000); $w.DestroyHandle() }).AddArgument($far)
$job = $ps.BeginInvoke(); $sw = [Diagnostics.Stopwatch]::StartNew(); while (-not $far.H -and $sw.Elapsed.TotalSeconds -lt 20) { [Threading.Thread]::Sleep(20) }
$ok = Show-MusicCorner $far.H; $far.Hang = $true; while (-not $far.Hung -and $sw.Elapsed.TotalSeconds -lt 30) { [Threading.Thread]::Sleep(20) }
$sw.Restart(); Restore-MusicWindow; $ms = $sw.ElapsedMilliseconds; [void]$far.Go.Set(); [void]$ps.EndInvoke($job); $ps.Dispose()
Assert ($ok -and $ms -lt 2500) "Tinop does not wait for a music app that hangs ($ok, $ms ms)"
Assert ((Find-MusicWindow) -is [long] -and (Test-LinkApp 'https')) 'no extra compiling when music starts'

# focus music settings: a broken link, and words that fit
$script:S.FocusMusicOn = $true; $script:S.FocusMusicWhen = 'login'
foreach ($gone in 'Q:\Gone\My music', 'Q:\Gone\My music\', 'tidal:playlist/My music') { $script:S.FocusMusic = $gone; $r1 = Test-Call { Get-MusicSummary }; Assert ($r1 -eq 'On - My music, once when your laptop starts') "a drive that isn't there does not either ('$r1')" }
foreach ($bad in 'https://', 'https:// my list', 'http:///x', 'https://exa mple.com/x') { $script:S.FocusMusic = $bad; $r1 = Test-Call { Get-MusicSummary }; Assert ($r1 -like 'On - *once when your laptop starts') "a broken link ('$bad') does not stop Settings from opening ('$r1')" }
Assert ((Test-Call { Test-MusicLink 'https://' }) -eq $false -and (Test-Call { Test-MusicLink 'my playlist' }) -eq $false -and (Test-Call { Test-MusicLink 'https://exa mple.com/x' }) -eq $false) 'a link that cannot work is not saved'
Assert ((Test-Call { Test-MusicLink $yt }) -eq $true -and (Test-Call { Test-MusicLink 'spotify:playlist:abc' }) -eq $true -and (Test-Call { Test-MusicLink 'open.spotify.com/playlist/abc' }) -eq $true) 'links that work are'
$script:S.FocusMusic = $yt; Show-MusicSettings $null -NoShow; $mc = $script:MusicCtl
Assert ($mc.On.Text -notlike '*session starts*' -and $mc.WhenHint.Text -like '*Play now*') "once at the start of the laptop: the words fit ('$($mc.On.Text)', '$($mc.WhenHint.Text)')"
$mc.When.SelectedIndex = 1; Assert ($mc.WhenHint.Text -like 'Starting work:*') 'and they change with the choice'
$script:LastMusicForm.Dispose(); $script:S.FocusMusicOn = $false; $script:S.FocusMusic = ''; & $usual

# a shortcut that another app already has: the same keys with Shift, and you are told once
& $usual; $script:KeysTold = ''; $script:FileNotes = @(); $script:Restarted = $false; $script:PausedUntil = $null; $script:FakeWithWindows = $false
$script:FakeTaken = @('Ctrl+Alt+B'); Start-HotKeys
Assert ((Get-HotKeyText 1) -eq 'Ctrl+Alt+Shift+B' -and (Get-HotKeyText 2) -eq 'Ctrl+Alt+S') "Ctrl+Alt+B is taken: Shift is added ('$(Get-HotKeyText 1)', '$(Get-HotKeyText 2)')"
$script:FakeWithWindows = $true; $script:FakeDnd = $true; $r1 = (Get-StartNote).Text; $script:FakeDnd = $false; $script:FakeWithWindows = $false
$r2 = (Get-StartNote).Text; $script:KeysTold = ''; Read-State; $r3 = (Get-StartNote).Text
Assert ($r1 -notlike '*another app*' -and $r2 -like '*Ctrl+Alt+B is already used by another app, so Tinop uses Ctrl+Alt+Shift+B for a break now.*') "the note at start says so ('$r2')"
Assert ($r3 -eq (Get-StartNote).Text -and $r3 -notlike '*another app*' -and $r3 -like 'I will remind you*') 'once, also after a restart (and not in a note you never got to see)'
Show-Settings -NoShow; Assert ($script:SetCtl.HkNote.Text -like '*Ctrl+Alt+B is already used by another app, so Tinop uses Ctrl+Alt+Shift+B for a break now.') "Settings says so too ('$($script:SetCtl.HkNote.Text)')"
$script:FakeTaken = @('Ctrl+Alt+B', 'Ctrl+Alt+Shift+B'); Start-HotKeys; $r1 = (Get-StartNote).Text
Assert ((Get-HotKeyText 1) -eq '' -and $script:HotKeyPlan[0].Note -like '*Pick other keys for a break now') 'taken with Shift too: no shortcut, and Settings asks for other keys'
$script:S.HotKeySnooze = 'Ctrl+Alt+Shift+B'; $script:FakeTaken = @('Ctrl+Alt+B'); Start-HotKeys; Assert ((Get-HotKeyText 1) -eq '' -and (Get-HotKeyText 2) -eq 'Ctrl+Alt+Shift+B') 'never the keys you chose for something else'
& $usual; $script:FakeTaken = @(); Start-HotKeys; $r1 = (Get-StartNote).Text; $script:FakeTaken = @('Ctrl+Alt+B'); Start-HotKeys
Assert ((Get-StartNote).Text -like '*another app*') 'free for a while and then taken again: worth a new note'
$script:FakeTaken = @(); $script:KeysTold = ''; Save-State; Start-HotKeys

# Tinop's own small box instead of Windows' light one: a question has two buttons, news has one
& $usual; $press = { param($b) [void][System.Windows.Forms.Button].GetMethod('OnClick', [Reflection.BindingFlags]'Instance, NonPublic').Invoke($b, @([EventArgs]::Empty)) }      # (PerformClick does nothing in a window that isn't showing)
$parts = { param($f, $kind) $todo = [System.Collections.Queue]::new(); $todo.Enqueue($f); while ($todo.Count) { $x = $todo.Dequeue(); if ($x -is $kind) { $x }; foreach ($y in $x.Controls) { $todo.Enqueue($y) } } }
$script:FakeYes = $false; $r1 = Show-Box $null "Delete your routine 'R & D'?" 'Delete' -Careful; $box = $script:LastBox; $btn = @(& $parts $box ([System.Windows.Forms.Button])); $lbl = @(& $parts $box ([System.Windows.Forms.Label]))
Assert ($r1 -eq $false -and $box.BackColor -eq $C_Bg -and $lbl.Count -eq 1 -and $lbl[0].Text -eq "Delete your routine 'R & D'?" -and -not $lbl[0].UseMnemonic -and $lbl[0].ForeColor -eq $C_Text) 'a question comes in a dark box'
Assert (($btn.Text -join ', ') -eq 'Delete, Cancel' -and $box.ActiveControl.Text -eq 'Cancel' -and $box.AcceptButton.Text -eq 'Cancel' -and $box.CancelButton.Text -eq 'Cancel' -and -not ($btn.BackColor -eq $script:Accents[0])) "something you can't undo: Enter and Esc both mean Cancel, and nothing is green"
$script:FakeYes = $true; $r1 = Show-Box $null 'Replace it?' 'Replace'; $box = $script:LastBox
Assert ($r1 -eq $true -and $box.ActiveControl.Text -eq 'Replace' -and $box.ActiveControl.BackColor -eq $script:Accents[0] -and $box.CancelButton.Text -eq 'Cancel') 'any other question: Enter goes ahead, Esc does not'
[void](Show-Box $null 'News.'); $box = $script:LastBox; Assert ((@(& $parts $box ([System.Windows.Forms.Button])).Text -join ', ') -eq 'OK' -and $box.AcceptButton -eq $box.CancelButton) 'news has one button, and Enter and Esc both close it'
$script:FakeHighContrast = $true; [void](Show-Box $null 'News.'); $script:FakeHighContrast = $false; Assert ($script:LastBox.BackColor -ne $C_Bg) "with high contrast on it keeps Windows' own colours"
$script:FakeYes = $false; $script:LastBox = $null; @($script:Tray.ContextMenuStrip.Items | Where-Object { $_.Text -eq 'Exit' })[0].PerformClick()
Assert ((@(& $parts $script:LastBox ([System.Windows.Forms.Label])).Text -join '') -eq 'Turn off stand-up reminders?' -and $script:LastBox.ActiveControl.Text -eq 'Cancel') 'Exit asks in it, and a stray Enter does not close Tinop'

# your own routines in Settings: replacing and deleting one asks first
& $usual; $script:S.MyRoutines = @(); [void](Save-MyRoutine 'Deep work' 47 3 $false 3 10); $realName = ${function:Read-RoutineName}; ${function:Read-RoutineName} = { $script:FakeName }; $script:FakeName = 'Deep work'
Show-Settings -NoShow; $sf = $script:LastSettingsForm; $cc = $script:SetCtl; $cc.Interval.Value = 44; $script:FakeYes = $false; & $press $cc.SaveAs
Assert ((@(& $parts $script:LastBox ([System.Windows.Forms.Label])).Text -join '') -eq "You already have a routine called 'Deep work'. Replace it?" -and @(Get-MyRoutines)[0].Interval -eq 47) 'the same name again: asked, and Cancel leaves it as it was'
$script:FakeYes = $true; & $press $cc.SaveAs; Assert (@(Get-MyRoutines).Count -eq 1 -and @(Get-MyRoutines)[0].Interval -eq 44) 'Replace replaces it'
$cc.Interval.Value = 43; $script:FakeName = 'Balanced'; & $press $cc.SaveAs; Assert ((@(& $parts $script:LastBox ([System.Windows.Forms.Label])).Text -join '') -like "'Balanced' is one of Tinop's own*" -and @(Get-MyRoutines).Count -eq 1) 'a name that is taken by Tinop is explained'
$cc.Interval.Value = 44; $script:FakeYes = $false; & $press $cc.DelRoutine; Assert ($script:LastBox.ActiveControl.Text -eq 'Cancel' -and @(Get-MyRoutines).Count -eq 1) 'deleting asks, and Cancel keeps it'
$script:FakeYes = $true; & $press $cc.DelRoutine; Assert (@(Get-MyRoutines).Count -eq 0) 'Delete deletes it'
$sf.Dispose(); ${function:Read-RoutineName} = $realName; $script:S.MyRoutines = @(); Save-Settings

# what stops Save is said in the window itself, next to the buttons, and goes once you change it
& $usual; $script:LastBox = $null; Show-Settings -NoShow; $sf = $script:LastSettingsForm; $cc = $script:SetCtl; $was = $sf.PreferredSize
$cc.Hours.Checked = $true; $cc.Start.SelectedItem = '09:00'; $cc.End.SelectedItem = '09:00'; & $script:ShowSettingsTab 2; & $press $sf.AcceptButton
Assert ($cc.Problem.Text -like 'The start and end times are the same.*' -and $cc.Problem.ForeColor -eq (Get-ErrorColor) -and $script:SettingsTab -eq 0 -and $sf.DialogResult -eq 'None' -and -not $script:LastBox) "the same time twice: Save waits, and says why ('$($cc.Problem.Text)')"
Assert ($sf.PreferredSize.Width -eq $was.Width -and $sf.PreferredSize.Height - $was.Height -le (Px 24)) "the window hardly grows for it ($was, now $($sf.PreferredSize))"
$cc.End.SelectedItem = '17:00'; Assert ($cc.Problem.Text -eq '') 'the words go as soon as you change the time'
$cc.CalOn.Checked = $true; $cc.CalUrl.Text = 'http://x.com/a.ics'; & $press $sf.AcceptButton; Assert ($cc.Problem.Text -like '*https://*' -and $script:SettingsTab -eq 1 -and $sf.DialogResult -eq 'None') 'a calendar link that will not work: the same'
$cc.CalUrl.Text = 'https://x.com/a.ics'; Assert ($cc.Problem.Text -eq ''); & $press $sf.AcceptButton; Assert ($sf.DialogResult -eq 'OK') 'and when nothing is wrong, Save saves'; $sf.Dispose()
# (Focus music: the words under the field itself, so that window, a tall one, doesn't grow past a small screen)
$script:S.FocusMusicOn = $true; $script:S.FocusMusic = 'https://x.com/a'; Show-MusicSettings $null -NoShow; $mf = $script:LastMusicForm; $mc = $script:MusicCtl
$tall = $mf.PreferredSize.Height; $about = [string]$mc.LocalHint.Text; $grey = Get-HintColor; $red = Get-ErrorColor
$mc.Link.Text = ''; & $press $mf.AcceptButton; Assert ($mc.LinkHint.Text -like 'Paste a playlist link*' -and $mc.LinkHint.ForeColor -eq $red -and $mf.DialogResult -eq 'None' -and -not $script:LastBox) "focus music: the words under the field say what is wrong ('$($mc.LinkHint.Text)')"
$mc.Link.Text = 'https://'; Assert ($mc.LinkHint.Text -notlike 'Paste*' -and $mc.LinkHint.ForeColor -eq $grey) 'until you type'
& $press $mf.AcceptButton; Assert ($mc.LinkHint.Text -like "That link won't work.*" -and $mc.LinkHint.ForeColor -eq $red -and $mf.PreferredSize.Height -le $tall) "a link that cannot work, and the window does not grow ($tall, now $($mf.PreferredSize.Height))"
$mc.KLocal.Checked = $true; Assert ($mc.LinkHint.Text -notlike 'That link*' -and $mc.LinkHint.ForeColor -eq $grey) 'or until you choose something else'
$mc.Local.Text = 'Q:\nowhere'; & $press $mf.AcceptButton; Assert ($mc.LocalHint.Text -like 'Pick a folder*' -and $mc.LocalHint.ForeColor -eq $red -and $mf.PreferredSize.Height -le $tall) 'a folder that is not there: the same'
$mc.Local.Text = 'Q:\nowhere else'; Assert ($about -like 'A folder*' -and $mc.LocalHint.Text -eq $about -and $mc.LocalHint.ForeColor -eq $grey) 'and the usual words come back'
$mc.On.Checked = $false; & $press $mf.AcceptButton; Assert ($mf.DialogResult -eq 'OK') 'with focus music off nothing is asked'; $mf.Dispose(); & $usual

# the windows: Settings, the heads-up, the break screen's size, the tray menu
Show-Settings -NoShow
Show-Settings -FirstRun -NoShow
Assert ((Fnt 8).Size -ge 9 -and (Fnt 12).Size -eq 12) 'no text smaller than 9 pt'
# the heads-up can be moved: a spot you dragged it to is kept, and always on the screen
$keepPhase = $script:Phase
Show-Warning
$script:WarnArea = [System.Drawing.Rectangle]::new(0, 0, 1920, 1040); $script:WarnSpot = @{ H = 'L'; X = 30; V = 'T'; Y = 40 }; Set-WarnPosition
Assert ($script:WarnForm.Left -eq 30 -and $script:WarnFinalY -eq 40) 'dragged near the top-left, it opens there, measured from that corner'
$script:WarnSpot = @{ H = 'R'; X = -5000; V = 'B'; Y = 99999 }; Set-WarnPosition
Assert ($script:WarnForm.Left -ge 0 -and $script:WarnForm.Right -le 1920 -and $script:WarnFinalY -ge 0) 'a remembered spot is kept on the screen'
$script:WarnSpot = $null; Set-WarnPosition
Assert ($script:WarnForm.Right -eq 1920 - (Px 16) -and $script:WarnForm.Bottom -eq 1040 - (Px 16)) 'with no spot, it sits in the bottom-right corner'
Hide-Warning; $script:Phase = $keepPhase
$keepScale = $script:TextScale
$script:TextScale = 1.0; Assert ((Get-BreakScale 1920 1080) -eq 1 -and [Math]::Abs((Get-BreakScale 1280 720) - 720 / 860) -lt 0.001) 'the break screen keeps its size, smaller only on a low screen'
$script:TextScale = 1.3; Assert ([Math]::Abs((Get-BreakScale 2560 1440) - 1.3) -lt 0.001 -and [Math]::Abs((Get-BreakScale 1920 1080) - 1080 / 860) -lt 0.001) 'the break screen grows with Windows'' Text size, as far as the screen allows'
$script:TextScale = $keepScale
$script:FakeDarkMenu = $true; Update-MenuLook; Assert ([System.Windows.Forms.ToolStripManager]::Renderer -is [DarkMenuRenderer]) 'Windows in dark mode: a dark tray menu'
$script:FakeDarkMenu = $false; Update-MenuLook; Assert ([System.Windows.Forms.ToolStripManager]::Renderer -isnot [DarkMenuRenderer]) 'light mode: Windows'' own menu'
Assert ($script:SetCtl.Tabs.TabCount -eq 4 -and $script:SetCtl.Tabs.Names[3] -eq 'Sounds & music' -and $script:SetCtl.Start -is [System.Windows.Forms.ComboBox] -and $script:SetCtl.Start.Items.Count -ge 96) 'Settings has its four pages, and times are picked from a list'
Assert ($script:SetCtl.LongEvery.AccessibleName -and $script:SetCtl.Interval.AccessibleName -eq 'Remind me to stand every' -and $script:SetCtl.CalUrl.AccessibleName) 'Settings fields have names for screen readers'
Assert ((Get-HoursProblem $true '09:00' '09:00') -like '*same*' -and -not (Get-HoursProblem $true '22:00' '02:00') -and -not (Get-HoursProblem $false '' '')) 'active hours: the same time twice is refused, overnight is fine'
Assert ((Get-CalendarProblem $true 'http://x.com/a.ics') -like '*https*' -and (Get-CalendarProblem $true ' ') -like 'Paste*' -and -not (Get-CalendarProblem $true 'webcal://x.com/a.ics') -and -not (Get-CalendarProblem $false 'nonsense')) 'a calendar link that will not work is caught on Save'
$script:S.CalendarOn = $true; $script:S.CalendarUrl = 'not a link'; Assert (-not (Test-CalendarOn)) 'a broken calendar link does not count as set up'
$script:S.CalendarOn = $false; $script:S.CalendarUrl = ''
$tcs = [System.Threading.Tasks.TaskCompletionSource[string]]::new(); $tcs.SetResult('<html>sign in</html>')
Assert ((Read-CalendarResult $tcs.Task).Text -like "*doesn't lead to a calendar*") 'a link to a web page is not a calendar'
$tcs = [System.Threading.Tasks.TaskCompletionSource[string]]::new(); $tcs.SetException([Exception]::new('No internet.')); $script:CalTask = $tcs.Task; $oldStatus = $script:CalStatus
Receive-CalendarFetch; Assert ($script:CalStatusBad -and $script:CalStatus -like 'Last check at *No internet. Tinop keeps*') 'a failed calendar read is kept for Settings to show'
$script:CalStatusBad = $false; $script:CalStatus = $oldStatus
$script:MiToday.Text = 'Today: -'
Update-Tray
Assert ($script:Tray.Text -like 'Tinop - *' -and $script:MiToday.Text -eq 'Today: -') 'tray text; the stats wait until the menu opens'
Update-Tray -Menu
Assert ($script:MiToday.Text -like 'Today: * done, * skipped   Streak: *') 'opening the menu fills in the stats'
Write-Output ('Tray menu: ' + $script:MiStatus.Text + ' | ' + $script:MiToday.Text)
$script:Tray.Dispose()
Remove-Item -Path $DataDir -Recurse -Force
Write-Output 'SMOKE OK'
return
