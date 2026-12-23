# Tinop - Updates.ps1
# The once-a-day "is there a newer Tinop?" check. It asks GitHub for the latest release of $UpdateRepo (set in
# Tinop.ps1). Read-only: nothing about you is sent, only "Tinop/<version>" as the app's name. If the release is
# newer, Tinop says so once and adds "Get Tinop x.y.z..." to the tray menu, which opens the release page in your
# browser. It never downloads or installs anything by itself. Off when $UpdateRepo is empty or in Settings.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

$script:Update = $null          # @{ Version; Url; Title } once a newer release has been found
$script:UpdateTask = $null      # the web request on its way
$script:UpdateManual = $false   # the request came from "Check for updates" (so always say the result)
$script:UpdateTold = ''         # the version a note has already been shown for
$script:UpdateTimer = $null

function Test-UpdatesSetUp { [bool]($UpdateRepo -and $UpdateRepo -match '^[\w.-]+/[\w.-]+$') }

# GitHub's answer -> @{ Version; Url; Title } for a published release newer than this Tinop, otherwise $null.
function Read-ReleaseInfo([string]$json, [string]$current = $TinopVersion, [string]$repo = $UpdateRepo) {
    $r = $json | ConvertFrom-Json
    if ($r.draft -or $r.prerelease) { return $null }
    $tag = ([string]$r.tag_name).TrimStart('v', 'V')
    $v = $null
    if (-not [version]::TryParse($tag, [ref]$v)) { return $null }
    if ($v -le [version]$current) { return $null }
    # only ever open this repository's own page on github.com
    $url = [string]$r.html_url
    if ($url -notlike "https://github.com/$repo/releases/*") { $url = "https://github.com/$repo/releases/latest" }
    @{ Version = $tag; Url = $url; Title = [string]$r.name }
}

function Start-UpdateCheck([switch]$Manual) {
    if (-not (Test-UpdatesSetUp) -or $script:Headless) { return }
    if (-not $Manual) {
        if (-not $script:S.UpdateCheck) { return }
        $last = [datetime]::MinValue
        [void][datetime]::TryParse([string]$script:S.LastUpdateCheck, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$last)
        if (((Get-Date) - $last).TotalHours -lt 20) { return }   # about once a day
    }
    if ($script:UpdateTask -and -not $script:UpdateTask.IsCompleted) { return }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $wc = [Net.WebClient]::new()
        $wc.Headers['User-Agent'] = "Tinop/$TinopVersion"
        $wc.Headers['Accept'] = 'application/vnd.github+json'
        $script:UpdateManual = [bool]$Manual
        $script:UpdateTask = $wc.DownloadStringTaskAsync("https://api.github.com/repos/$UpdateRepo/releases/latest")
        if ($script:UpdateTimer) { $script:UpdateTimer.Interval = 1000 }   # look for the answer every second until it's here
    } catch { if ($Manual) { Write-Log "update check: $_" } }
}

# Picks up GitHub's answer once it has arrived.
function Receive-UpdateCheck {
    $t = $script:UpdateTask
    if (-not $t -or -not $t.IsCompleted) { return }
    $script:UpdateTask = $null
    if ($script:UpdateTimer) { $script:UpdateTimer.Interval = 60000 }
    $manual = $script:UpdateManual; $script:UpdateManual = $false
    if ($t.IsFaulted -or $t.IsCanceled) {
        # offline, or nothing published yet: try again later, and only say so when you asked
        $err = $(if ($t.Exception) { $t.Exception.GetBaseException().Message } else { 'cancelled' })
        if ($manual) {
            Show-Toast "Couldn't check for updates" $(if ($err -match '404') { 'No Tinop release has been published yet.' } else { "Tinop couldn't reach GitHub. Check your internet connection and try again." }) 8
        }
        return
    }
    $script:S.LastUpdateCheck = (Get-Date).ToString('o'); Save-Settings
    $script:Update = $null
    try { $script:Update = Read-ReleaseInfo $t.Result } catch { Write-Log "update info: $_" }
    Show-UpdateNote -Manual:$manual
    Update-Tray
}
# Tells you about a newer Tinop, once for each version (after Do not disturb). When you asked, it always answers.
function Show-UpdateNote([switch]$Manual) {
    $u = $script:Update
    if (-not $u) { if ($Manual) { Show-Toast 'You have the latest Tinop' "Version $TinopVersion." 6 }; return }
    if (-not $Manual -and ($script:UpdateTold -eq $u.Version -or (Test-QuietNow))) { return }
    $script:UpdateTold = $u.Version
    Show-Toast "Tinop $($u.Version) is available" ('You have {0}. Right-click the Tinop icon and choose "Get Tinop {1}..." to download it.' -f $TinopVersion, $u.Version) 12
}

function Open-Update { if ($script:Update) { Start-Process $script:Update.Url } }   # the release page, in your browser

# Wakes once a minute: the first check 2 minutes after Tinop starts, then hourly (each only goes online
# when the last successful check was 20+ hours ago).
function Start-UpdateTimer {
    if (-not (Test-UpdatesSetUp)) { return }
    $script:UpdateMinutes = 0
    $script:UpdateTimer = [System.Windows.Forms.Timer]::new(); $script:UpdateTimer.Interval = 60000
    $script:UpdateTimer.add_Tick({
        try {
            if ($script:UpdateTask) { Receive-UpdateCheck; return }
            Show-UpdateNote                                       # (one that had to wait for Do not disturb)
            $script:UpdateMinutes++
            if ($script:UpdateMinutes % 60 -eq 2) { Start-UpdateCheck }
        } catch { Write-Log "updates: $_" }
    })
    $script:UpdateTimer.Start()
}
