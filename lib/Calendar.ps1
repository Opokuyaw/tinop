# Tinop - Calendar.ps1
# Calendar awareness from a private calendar link (the "secret iCal address" Google, Outlook and iCloud give you).
# Tinop reads it every 15 minutes (keeping a copy for when you're offline), works out your busy meetings for the
# next two days - repeating ones, exceptions and time zones included - and the timer then takes a break BEFORE a
# meeting rather than during it, and holds breaks while one is on. The link only reads; it stays on this PC.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

$CalendarCache = Join-Path $DataDir 'calendar.ics'
$script:CalEvents = @()            # busy meetings from yesterday to two days ahead: @{ Start; End; Title; Key } (local times)
$script:CalStatus = ''             # what the last read found, for Settings
$script:CalFetchedAt = [DateTime]::MinValue
$script:CalExpandedAt = [DateTime]::MinValue
$script:CalRaw = @()               # the parsed events, kept so the next days can be worked out without reading again
$script:CalTask = $null
$script:CalTimer = $null
$script:CalZones = @{}
$script:PulledFor = ''             # the meeting a break was already brought forward for
$script:PulledMeeting = $null

# ---- reading the calendar format (RFC 5545)
function ConvertFrom-IcsText([string]$v) { $v.Replace('\n', ' ').Replace('\N', ' ').Replace('\,', ',').Replace('\;', ';').Replace('\\', '\').Trim() }
# Splits the file into lines (joining folded ones) and each line into name, parameters and value.
function Read-IcsLines([string]$text) {
    $text = ($text -replace "`r`n", "`n") -replace "`n[ `t]", ''          # a line starting with a space continues the last
    foreach ($line in $text.Split("`n")) {
        if (-not $line) { continue }
        $i = -1; $q = $false
        for ($k = 0; $k -lt $line.Length; $k++) { $c = $line[$k]; if ($c -eq '"') { $q = -not $q } elseif ($c -eq ':' -and -not $q) { $i = $k; break } }
        if ($i -lt 1) { continue }
        $head = $line.Substring(0, $i).Split(';')
        $params = @{}
        foreach ($p in $head | Select-Object -Skip 1) { $e = $p.IndexOf('='); if ($e -gt 0) { $params[$p.Substring(0, $e).ToUpperInvariant()] = $p.Substring($e + 1).Trim('"') } }
        @{ Name = $head[0].ToUpperInvariant(); Params = $params; Value = $line.Substring($i + 1) }
    }
}
# The events and time zones in a calendar file.
function ConvertFrom-Ics([string]$text) {
    $events = [System.Collections.ArrayList]::new(); $zones = @{}
    $cur = $null; $zone = $null; $inSub = ''
    foreach ($l in Read-IcsLines $text) {
        switch ($l.Name) {
            'BEGIN' {
                if ($l.Value -eq 'VEVENT') { $cur = @{ ExDates = [System.Collections.ArrayList]::new() } }
                elseif ($l.Value -eq 'VTIMEZONE') { $zone = @{} }
                elseif ($zone -and $l.Value -in 'STANDARD', 'DAYLIGHT') { $inSub = $l.Value }
                elseif ($cur) { $inSub = $l.Value }                                         # an alarm inside an event: skip its lines
                continue
            }
            'END' {
                if ($l.Value -eq 'VEVENT' -and $cur) { [void]$events.Add($cur); $cur = $null }
                elseif ($l.Value -eq 'VTIMEZONE' -and $zone) { if ($zone.Id) { $zones[$zone.Id] = $zone }; $zone = $null }
                else { $inSub = '' }
                continue
            }
        }
        if ($zone) {
            if ($l.Name -eq 'TZID') { $zone.Id = $l.Value }
            elseif ($l.Name -eq 'TZOFFSETTO' -and $inSub -eq 'STANDARD' -and -not $zone.Std) { $zone.Std = $l.Value }
            continue
        }
        if (-not $cur -or $inSub) { continue }
        switch ($l.Name) {
            'UID' { $cur.Uid = $l.Value }
            'SUMMARY' { $cur.Title = ConvertFrom-IcsText $l.Value }
            'DTSTART' { $cur.Start = $l }
            'DTEND' { $cur.End = $l }
            'DURATION' { $cur.Duration = $l.Value }
            'RRULE' { $cur.RRule = $l.Value }
            'EXDATE' { [void]$cur.ExDates.Add($l) }
            'RECURRENCE-ID' { $cur.RecurrenceId = $l }
            'TRANSP' { $cur.Transp = $l.Value.ToUpperInvariant() }
            'STATUS' { $cur.Status = $l.Value.ToUpperInvariant() }
        }
    }
    @{ Events = @($events); Zones = $zones }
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
        try {
            if (-not ('TinopIcu.Native' -as [type])) {
                Add-Type -Namespace TinopIcu -Name Native -MemberDefinition '[DllImport("icu.dll", CharSet = CharSet.Unicode)] public static extern int ucal_getWindowsTimeZoneID(string id, int len, System.Text.StringBuilder winid, int cap, ref int status);'
            }
            $sb = [Text.StringBuilder]::new(128); $st = 0
            $n = [TinopIcu.Native]::ucal_getWindowsTimeZoneID($iana, $iana.Length, $sb, 128, [ref]$st)
            if ($n -gt 0 -and $st -le 0) { $tz = [TimeZoneInfo]::FindSystemTimeZoneById($sb.ToString(0, $n)) }
        } catch {}
    }
    if (-not $tz -and $zones -and $zones.ContainsKey($tzid) -and $zones[$tzid].Std -match '^([+-])(\d{2})(\d{2})') {
        # last resort: the calendar's own standard offset (no summer time)
        $off = [TimeSpan]::new([int]$Matches[2], [int]$Matches[3], 0); if ($Matches[1] -eq '-') { $off = -$off }
        try { $tz = [TimeZoneInfo]::CreateCustomTimeZone($tzid, $off, $tzid, $tzid) } catch {}
    }
    $script:CalZones[$tzid] = $tz
    $tz
}
# One calendar time -> @{ Wall (the time as written); Zone (or $null: local / UTC handled); Utc; AllDay }
function ConvertFrom-IcsDate($line, $zones) {
    $v = [string]$line.Value; $p = $line.Params
    if ($p.VALUE -eq 'DATE' -or $v -match '^\d{8}$') {
        return @{ Wall = [datetime]::ParseExact($v.Substring(0, 8), 'yyyyMMdd', $null); Zone = $null; Utc = $false; AllDay = $true }
    }
    $isUtc = $v.EndsWith('Z')
    $wall = [datetime]::ParseExact($v.TrimEnd('Z').Substring(0, 15), 'yyyyMMddTHHmmss', [Globalization.CultureInfo]::InvariantCulture)
    $zone = $(if (-not $isUtc -and $p.TZID) { Resolve-IcsZone $p.TZID $zones } else { $null })
    @{ Wall = $wall; Zone = $zone; Utc = $isUtc; AllDay = $false }
}
# A time as written in the calendar -> local time on this PC.
function ConvertTo-LocalTime([datetime]$wall, $d) {
    if ($d.Utc) { return [DateTime]::SpecifyKind($wall, 'Utc').ToLocalTime() }
    if ($d.Zone) { return [TimeZoneInfo]::ConvertTime([DateTime]::SpecifyKind($wall, 'Unspecified'), $d.Zone, [TimeZoneInfo]::Local) }
    [DateTime]::SpecifyKind($wall, 'Local')                                                    # "floating": as written, here
}
function ConvertFrom-IcsDuration([string]$v) {
    if ($v -match '^([+-])?P(\d+)W$') { $t = [TimeSpan]::FromDays(7 * [int]$Matches[2]); if ($Matches[1] -eq '-') { $t = -$t }; return $t }
    try { [System.Xml.XmlConvert]::ToTimeSpan($v) } catch { [TimeSpan]::Zero }
}

# ---- repeating meetings: the wall times of every occurrence up to $until (and within COUNT / UNTIL)
$script:WeekDays = @{ MO = 'Monday'; TU = 'Tuesday'; WE = 'Wednesday'; TH = 'Thursday'; FR = 'Friday'; SA = 'Saturday'; SU = 'Sunday' }
function Get-NthWeekday([int]$year, [int]$month, [string]$dayName, [int]$n) {
    $days = [DateTime]::DaysInMonth($year, $month)
    $all = @(1..$days | ForEach-Object { [datetime]::new($year, $month, $_) } | Where-Object { [string]$_.DayOfWeek -eq $dayName })
    if ($n -gt 0 -and $n -le $all.Count) { return $all[$n - 1] }
    if ($n -lt 0 -and -$n -le $all.Count) { return $all[$all.Count + $n] }
    $null
}
function Get-RecurrenceWalls([datetime]$start, [string]$rrule, [datetime]$untilWall) {
    $r = @{}; foreach ($part in $rrule.Split(';')) { $e = $part.IndexOf('='); if ($e -gt 0) { $r[$part.Substring(0, $e).ToUpperInvariant()] = $part.Substring($e + 1) } }
    $freq = [string]$r['FREQ']; $iv = [Math]::Max(1, [int]$(if ($r['INTERVAL']) { $r['INTERVAL'] } else { 1 }))
    # (read by name: $r.COUNT would give the table's own size when the rule has no COUNT)
    $count = $(if ($r.ContainsKey('COUNT')) { [int]$r['COUNT'] } else { 0 })
    $stop = $untilWall
    if ($r['UNTIL']) {
        $u = $r['UNTIL']
        $uw = $(if ($u -match '^\d{8}$') { [datetime]::ParseExact($u, 'yyyyMMdd', $null).AddDays(1).AddSeconds(-1) } else { [datetime]::ParseExact($u.TrimEnd('Z').Substring(0, 15), 'yyyyMMddTHHmmss', [Globalization.CultureInfo]::InvariantCulture) })
        if ($u.EndsWith('Z')) { $uw = [DateTime]::SpecifyKind($uw, 'Utc').ToLocalTime() }   # (close enough for a stop date)
        if ($uw -lt $stop) { $stop = $uw }
    }
    $byDay = @(); if ($r['BYDAY']) { $byDay = $r['BYDAY'].Split(',') }
    $byMonthDay = @(); if ($r['BYMONTHDAY']) { $byMonthDay = @($r['BYMONTHDAY'].Split(',') | ForEach-Object { [int]$_ }) }
    $tod = $start.TimeOfDay
    $out = [System.Collections.ArrayList]::new(); $n = 0; $guard = 0
    $emit = { param($w) if ($w -lt $start) { return $true }; if ($w -gt $stop) { return $false }; $script:CalN++; [void]$out.Add($w); if ($count -and $script:CalN -ge $count) { return $false }; $true }
    $script:CalN = 0
    switch ($freq) {
        'DAILY' {
            for ($d = $start.Date; $d.Add($tod) -le $stop -and $guard -lt 20000; $d = $d.AddDays($iv)) { $guard++
                if ($byDay.Count -and -not ($byDay | Where-Object { $script:WeekDays[$_.Substring($_.Length - 2)] -eq [string]$d.DayOfWeek })) { continue }
                if (-not (& $emit $d.Add($tod))) { break } }
        }
        'WEEKLY' {
            $names = $(if ($byDay.Count) { @($byDay | ForEach-Object { $script:WeekDays[$_.Substring($_.Length - 2)] }) } else { @([string]$start.DayOfWeek) })
            $order = 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
            $offs = @($names | ForEach-Object { [array]::IndexOf($order, $_) } | Sort-Object)
            $week = $start.Date.AddDays(-[array]::IndexOf($order, [string]$start.DayOfWeek))       # weeks start on Monday
            $done = $false
            for (; $week -le $stop -and $guard -lt 20000 -and -not $done; $week = $week.AddDays(7 * $iv)) { $guard++
                foreach ($o in $offs) { if (-not (& $emit $week.AddDays($o).Add($tod))) { $done = $true; break } } }
        }
        'MONTHLY' {
            $m = [datetime]::new($start.Year, $start.Month, 1); $done = $false
            for (; $m -le $stop -and $guard -lt 5000 -and -not $done; $m = $m.AddMonths($iv)) { $guard++
                $days = @()
                if ($byDay.Count) {
                    foreach ($bd in $byDay) {
                        $num = $bd.Substring(0, $bd.Length - 2); $nm = $script:WeekDays[$bd.Substring($bd.Length - 2)]
                        if ($num -match '^[+-]?\d+$') { $x = Get-NthWeekday $m.Year $m.Month $nm ([int]$num); if ($x) { $days += $x } }
                        else { $days += @(1..[DateTime]::DaysInMonth($m.Year, $m.Month) | ForEach-Object { [datetime]::new($m.Year, $m.Month, $_) } | Where-Object { [string]$_.DayOfWeek -eq $nm }) }
                    }
                } else {
                    $mds = $(if ($byMonthDay.Count) { $byMonthDay } else { @($start.Day) })
                    foreach ($md in $mds) { $dim = [DateTime]::DaysInMonth($m.Year, $m.Month); $dd = $(if ($md -lt 0) { $dim + $md + 1 } else { $md }); if ($dd -ge 1 -and $dd -le $dim) { $days += [datetime]::new($m.Year, $m.Month, $dd) } }
                }
                foreach ($d in ($days | Sort-Object)) { if (-not (& $emit $d.Add($tod))) { $done = $true; break } }
            }
        }
        'YEARLY' {
            for ($y = $start.Year; $guard -lt 500; $y += $iv) { $guard++
                if ($start.Month -eq 2 -and $start.Day -eq 29 -and -not [DateTime]::IsLeapYear($y)) { continue }
                $w = [datetime]::new($y, $start.Month, $start.Day).Add($tod); if ($w -gt $stop) { break }
                if (-not (& $emit $w)) { break } }
        }
        default { [void]$out.Add($start) }
    }
    @($out)
}

# ---- the busy meetings between $from and $to (local times), from parsed calendar data
function Get-CalendarMeetings($cal, [datetime]$from, [datetime]$to) {
    $zones = $cal.Zones
    $overrides = @{}                                         # moved or cancelled single meetings of a series: uid|original start
    foreach ($e in $cal.Events) {
        if (-not $e.RecurrenceId -or -not $e.Uid) { continue }
        try { $rd = ConvertFrom-IcsDate $e.RecurrenceId $zones; $overrides["$($e.Uid)|$((ConvertTo-LocalTime $rd.Wall $rd).ToString('yyyyMMddHHmm'))"] = $e } catch {}
    }
    $list = [System.Collections.ArrayList]::new()
    $add = {
        param($e, [datetime]$s, [datetime]$en)
        if ($e.Status -eq 'CANCELLED' -or $e.Transp -eq 'TRANSPARENT') { return }   # cancelled, or marked "free"
        $len = ($en - $s).TotalHours
        if ($len -le 0 -or $len -ge 8) { return }                                   # all-day-ish blocks (out of office...) aren't meetings
        if ($en -le $from -or $s -ge $to) { return }
        $t = $(if ($e.Title) { $e.Title } else { 'Meeting' })
        [void]$list.Add(@{ Start = $s; End = $en; Title = $t; Key = "$($e.Uid)|$($s.ToString('yyyyMMddHHmm'))" })
    }
    foreach ($e in $cal.Events) {
        if (-not $e.Start) { continue }
        try {
            $d = ConvertFrom-IcsDate $e.Start $zones
            if ($d.AllDay) { continue }
            $dur = $(if ($e.End) { $de = ConvertFrom-IcsDate $e.End $zones; (ConvertTo-LocalTime $de.Wall $de) - (ConvertTo-LocalTime $d.Wall $d) }
                     elseif ($e.Duration) { ConvertFrom-IcsDuration $e.Duration } else { [TimeSpan]::Zero })
            if ($e.RecurrenceId) {                                                       # a moved single meeting: shown as itself
                $s = ConvertTo-LocalTime $d.Wall $d; & $add $e $s ($s + $dur); continue
            }
            if (-not $e.RRule) { $s = ConvertTo-LocalTime $d.Wall $d; & $add $e $s ($s + $dur); continue }
            $ex = @{}
            foreach ($x in $e.ExDates) { foreach ($v in $x.Value.Split(',')) { try { $xd = ConvertFrom-IcsDate @{ Value = $v; Params = $x.Params } $zones; $ex[(ConvertTo-LocalTime $xd.Wall $xd).ToString('yyyyMMddHHmm')] = 1 } catch {} } }
            # work in the meeting's own time zone (so a 10:00 meeting stays at 10:00 across summer time), then convert
            $untilWall = $to.AddDays(2)
            foreach ($w in Get-RecurrenceWalls $d.Wall $e.RRule $untilWall) {
                $s = ConvertTo-LocalTime $w $d
                $k = $s.ToString('yyyyMMddHHmm')
                if ($ex.ContainsKey($k)) { continue }                                     # one meeting of the series deleted
                if ($e.Uid -and $overrides.ContainsKey("$($e.Uid)|$k")) { continue }       # moved: its own entry above
                & $add $e $s ($s + $dur)
            }
        } catch { Write-Log "calendar event: $_" }
    }
    @($list | Sort-Object { $_.Start })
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
function Start-CalendarFetch {
    if (-not (Test-CalendarOn) -or $script:Headless) { return }
    if ($script:CalTask -and -not $script:CalTask.IsCompleted) { return }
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
