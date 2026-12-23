# Tinop - Calendar.ps1
# Calendar awareness from a private calendar link (the "secret iCal address" Google, Outlook and iCloud give you).
# Tinop reads it every 15 minutes (keeping a copy for when you're offline), works out your busy meetings for the
# next two days - repeating ones, exceptions and time zones included - and the timer then takes a break BEFORE a
# meeting rather than during it, and holds breaks while one is on. The link only reads; it stays on this PC.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

$CalendarCache = Join-Path $DataDir 'calendar.ics'
$script:CalEvents = @()            # busy meetings from yesterday to two days ahead: Start, End, Title, Key (local times)
$script:CalStatus = ''             # what the last read found, for Settings
$script:CalFetchedAt = [DateTime]::MinValue
$script:CalExpandedAt = [DateTime]::MinValue
$script:CalRaw = @()               # the parsed events, kept so the next days can be worked out without reading again
$script:CalTask = $null
$script:CalTimer = $null
$script:CalTaskAt = [DateTime]::MinValue      # when that read was started
$script:CalZones = @{}
$script:PulledFor = ''             # the meeting a break was already brought forward for
$script:PulledMeeting = $null

# ---- the events in a calendar file, and the busy meetings among them between $from and $to (local times)
# (Reading the file and working out the repeats is compiled, for speed: IcsFile in Native.ps1.)
function ConvertFrom-Ics([string]$text) { [IcsFile]::Read($text) }
function Get-CalendarMeetings($cal, [datetime]$from, [datetime]$to) {
    $zones = [System.Collections.Generic.Dictionary[string, TimeZoneInfo]]::new()
    foreach ($id in $cal.ZoneNames) { $zones[$id] = Resolve-IcsZone $id $cal.Zones }
    $cal.Meetings($from, $to, $zones)
    if ($cal.Problem) { Write-Log "calendar event: $($cal.Problem)" }
}
# A calendar time zone name -> a Windows time zone. Calendars use names like "Africa/Accra" (Windows 10 and 11
# translate those through their built-in ICU library) or Windows names like "W. Europe Standard Time".
function Resolve-IcsZone([string]$tzid, $zones) {
    if (-not $tzid) { return $null }
    if ($script:CalZones.ContainsKey($tzid)) { return $script:CalZones[$tzid] }
    $tz = $null
    try { $tz = [TimeZoneInfo]::FindSystemTimeZoneById($tzid) } catch {}
    if (-not $tz) {
        $iana = $tzid
        if ($iana -match '([A-Za-z_]+/[A-Za-z_\-+0-9]+(/[A-Za-z_\-]+)?)$') { $iana = $Matches[1] }   # "/mozilla.org/.../Europe/London" -> "Europe/London"
        $win = [SubNative]::WindowsZone($iana)
        if ($win) { try { $tz = [TimeZoneInfo]::FindSystemTimeZoneById($win) } catch {} }
    }
    if (-not $tz -and $zones -and $zones.ContainsKey($tzid) -and $zones[$tzid] -match '^([+-])(\d{2})(\d{2})') {
        # last resort: the calendar's own standard offset (no summer time)
        $off = [TimeSpan]::new([int]$Matches[2], [int]$Matches[3], 0); if ($Matches[1] -eq '-') { $off = -$off }
        try { $tz = [TimeZoneInfo]::CreateCustomTimeZone($tzid, $off, $tzid, $tzid) } catch {}
    }
    $script:CalZones[$tzid] = $tz
    $tz
}

# ---- what the timer asks
function Update-CalendarWindow {
    if (-not $script:CalRaw -or -not $script:CalRaw.Events) { $script:CalEvents = @(); return }
    $now = Get-Date
    $script:CalEvents = @(Get-CalendarMeetings $script:CalRaw $now.Date.AddDays(-1) $now.Date.AddDays(3))
    $script:CalExpandedAt = [DateTime]::UtcNow
}
function Test-CalendarOn { [bool]$script:S.CalendarOn -and [bool](ConvertTo-CalendarUrl ([string]$script:S.CalendarUrl)) }
function Get-CurrentMeeting([datetime]$now = (Get-Date)) {
    if (-not (Test-CalendarOn)) { return $null }
    if (([DateTime]::UtcNow - $script:CalExpandedAt).TotalHours -ge 1) { Update-CalendarWindow }   # a new day needs its meetings worked out
    $script:CalEvents | Where-Object { $_.Start -le $now -and $_.End -gt $now } | Select-Object -First 1
}
function Get-NextMeeting([datetime]$now = (Get-Date)) {
    if (-not (Test-CalendarOn)) { return $null }
    $script:CalEvents | Where-Object { $_.Start -gt $now } | Select-Object -First 1
}

# ---- reading the link
function Set-CalendarText([string]$text, [switch]$Save) {
    $cal = ConvertFrom-Ics $text
    $script:CalRaw = $cal
    Update-CalendarWindow
    if ($Save) { try { [IO.File]::WriteAllText($CalendarCache, $text, [Text.UTF8Encoding]::new($false)) } catch { Write-Log "calendar cache: $_" } }
    $today = @($script:CalEvents | Where-Object { $_.Start.Date -eq (Get-Date).Date -and $_.End -gt (Get-Date) })
    $next = Get-NextMeeting
    $script:CalStatus = $(if (-not $cal.Events.Count) { 'The link works, but the calendar is empty.' }
        else { '{0} more meeting{1} today.{2}' -f $today.Count, $(if ($today.Count -eq 1) { '' } else { 's' }), $(if ($next) { ' Next: ' + (Format-Meeting $next) } else { '' }) })
    $cal.Events.Count
}
function Format-Meeting($m) {
    if (-not $m) { return '' }
    $day = $(if ($m.Start.Date -eq (Get-Date).Date) { '' } elseif ($m.Start.Date -eq (Get-Date).Date.AddDays(1)) { 'tomorrow ' } else { $m.Start.ToString('ddd ') })
    $t = $m.Title; if ($t.Length -gt 40) { $t = $t.Substring(0, 39) + '...' }
    '{0}{1} {2}' -f $day, $m.Start.ToString('t'), $t
}
function ConvertTo-CalendarUrl([string]$url) {
    $u = $url.Trim().Trim('"')
    if ($u -match '^webcals?://') { $u = $u -replace '^webcals?://', 'https://' }       # Apple's links
    if ($u -notmatch '^https://') { return '' }                                          # only secure links
    $u
}
function Read-CalendarCache { if (Test-Path $CalendarCache) { try { [void](Set-CalendarText ([IO.File]::ReadAllText($CalendarCache))) } catch { Write-Log "calendar cache read: $_" } } }
# Starts reading a link in the background; returns the download (a Task) to look at once it's done.
function Start-CalendarDownload([string]$u) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $wc = [Net.WebClient]::new(); $wc.Encoding = [Text.Encoding]::UTF8; $wc.Headers['User-Agent'] = "Tinop/$TinopVersion"
    $wc.DownloadStringTaskAsync($u)
}
# What a finished download found: @{ Ok; Text } (and the calendar is read in when it worked).
function Read-CalendarResult($task) {
    if ($task.IsFaulted -or $task.IsCanceled) {
        $why = $(if ($task.Exception) { $task.Exception.GetBaseException().Message } else { 'it took too long.' })
        return @{ Ok = $false; Text = "Couldn't read the calendar: $why" }
    }
    $text = [string]$task.Result
    if ($text.Length -gt 10MB -or $text -notmatch 'BEGIN:VCALENDAR') { return @{ Ok = $false; Text = "That link doesn't lead to a calendar. Copy the private iCal (.ics) address." } }
    try { $n = Set-CalendarText $text -Save } catch { return @{ Ok = $false; Text = "Couldn't read the calendar: $($_.Exception.Message)" } }
    $script:CalFetchedAt = [DateTime]::UtcNow; $script:CalStatusBad = $false
    @{ Ok = $true; Text = $script:CalStatus; Count = $n }
}
# Still waiting for an answer? (Not for longer than 5 minutes: a laptop that slept halfway never gets one.)
function Test-CalendarReading { $script:CalTask -and -not $script:CalTask.IsCompleted -and ([DateTime]::UtcNow - $script:CalTaskAt).TotalMinutes -lt 5 }
function Start-CalendarFetch {
    if (-not (Test-CalendarOn) -or $script:Headless -or (Test-CalendarReading)) { return }
    $script:CalTaskAt = [DateTime]::UtcNow
    try { $script:CalTask = Start-CalendarDownload (ConvertTo-CalendarUrl ([string]$script:S.CalendarUrl)) } catch { Write-Log "calendar fetch: $_" }
}
# Picks up a finished read. If it didn't work, Tinop keeps the last copy, tries again later, and Settings says why.
function Receive-CalendarFetch {
    $t = $script:CalTask
    if (-not $t -or -not $t.IsCompleted) { return }
    $script:CalTask = $null
    $r = Read-CalendarResult $t
    if (-not $r.Ok) {
        $why = $r.Text.TrimEnd(); if ($why -notmatch '[.!?]$') { $why += '.' }
        $script:CalStatus = 'Last check at {0}: {1} Tinop keeps using the last copy it read and tries again in 15 minutes.' -f (Get-Date).ToString('t'), $why
        $script:CalStatusBad = $true; Write-Log "calendar: $($r.Text)"
    }
}
# Every minute: pick up a finished read; read again every 15 minutes.
function Start-CalendarTimer {
    Read-CalendarCache
    $script:CalTimer = [System.Windows.Forms.Timer]::new(); $script:CalTimer.Interval = 60000
    $script:CalTimer.add_Tick({
        try {
            Receive-CalendarFetch
            if ((Test-CalendarOn) -and ([DateTime]::UtcNow - $script:CalFetchedAt).TotalMinutes -ge 15) { Start-CalendarFetch }
        } catch { Write-Log "calendar: $_" }
    })
    $script:CalTimer.Start()
    if (Test-CalendarOn) { Start-CalendarFetch }
}
