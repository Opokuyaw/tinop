# Tinop - Media.ps1
# Pausing videos and music during a break, and focus music (links, apps, and folders Tinop plays itself).
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- pausing videos and music during a break
# Uses Windows' own media controls (the play/pause shown in the volume pop-up), which YouTube in Chrome/Edge,
# Spotify and most players support. Only things that are actually playing get paused, and only those are
# started again after the break - so it never starts something that was already stopped.
$script:MediaReady = $false
$script:PausedMedia = @()
function Initialize-Media {
    try {
        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        $null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
        $asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
            $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
        $script:AsTaskMgr = $asTask.MakeGenericMethod([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
        $script:AsTaskBool = $asTask.MakeGenericMethod([bool])
        $script:MediaReady = $true
    } catch { Write-Log "media controls unavailable: $_" }
}
function Get-MediaManager {
    if (-not $script:MediaMgr) {
        $t = $script:AsTaskMgr.Invoke($null, @([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()))
        if ($t.Wait(3000)) { $script:MediaMgr = $t.Result }
    }
    $script:MediaMgr
}
# When Tinop itself last pressed play or pause (and which), so a change it caused is never taken for something you
# did. Only the same kind counts: a pause just after Tinop pressed play is yours.
$script:MediaActAt = [DateTime]::MinValue
$script:MediaActKind = ''
function Set-MediaActed([string]$kind = 'play') { $script:MediaActAt = [DateTime]::UtcNow; $script:MediaActKind = $kind }
function Wait-MediaOp($op, [string]$kind = 'play') { Set-MediaActed $kind; $t = $script:AsTaskBool.Invoke($null, @($op)); [void]$t.Wait(2000) }

# ---- music or video? Music keeps playing through a break; videos pause.
# Windows doesn't always say which a player is (browsers often call everything "music"), so Tinop goes by the player:
# music apps (and the YouTube Music app) are music; browser tabs are videos unless the page names an album, as music
# sites do; so must any other app that says it plays music, because voice recorders and chat apps say so too.
$script:MusicAppPattern = 'spotify|AppleMusic|AppleInc\.|iTunes|foobar2000|AIMP|MusicBee|winamp|Deezer|TIDAL|AmazonMusic|Audacious|MediaMonkey|Qobuz|SoundCloud'
$script:BrowserPattern = '^(chrome|msedge|firefox|opera|brave|vivaldi|Microsoft\.MicrosoftEdge|308046B0AF4A39CB)'   # (the last is Firefox's id)
function Get-MediaAlbum($session) {
    try {
        if (-not $script:AsTaskProps) {
            $asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
                $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
            $script:AsTaskProps = $asTask.MakeGenericMethod([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        }
        $t = $script:AsTaskProps.Invoke($null, @($session.TryGetMediaPropertiesAsync()))
        if ($t.Wait(1500)) { return [string]$t.Result.AlbumTitle }
    } catch {}
    ''
}
function Test-MusicPlayer($session, [string]$album = $null) {
    $id = [string]$session.SourceAppUserModelId
    if ($id -eq $script:OwnMediaId) { return $true }                                       # Tinop's own folder player
    $yt = Find-YtMusicApp
    if ($yt -and $id -match (Get-AppIdPattern $yt.AppId)) { return $true }                  # the YouTube Music app
    if ($id -match $script:MusicAppPattern) { return $true }
    $type = ''; try { $type = [string]$session.GetPlaybackInfo().PlaybackType } catch {}
    if ($type -eq 'Video') { return $false }
    if ($type -eq 'Music' -and $id -match 'ZuneMusic|wmplayer') { return $true }            # Windows' own music player
    if ($type -ne 'Music' -and $id -notmatch $script:BrowserPattern) { return $false }
    if (-not $PSBoundParameters.ContainsKey('album')) { $album = Get-MediaAlbum $session }
    [bool]$album                                                                             # a music site or player names an album; a video, a recording or a chat doesn't
}

# ---- watching a video in an ordinary window? Then you're still sitting there, even without touching the mouse or
# keyboard (full screen counts as busy already). Music doesn't count, nor does the tab your focus music plays in. A video
# on show also keeps the screen on, so one playing out of sight in another tab doesn't count either. After 2 hours without
# a touch, nobody is likely to be watching.
$script:WatchingAt = [DateTime]::MinValue; $script:WatchingLast = $false; $script:FakeWatching = $false
$script:ThereAt = [DateTime]::MinValue      # when you were last in a call or watching something (see Invoke-Tick)
function Test-VideoPlaying($sessions) {
    foreach ($s in $sessions) {
        if ([string]$s.GetPlaybackInfo().PlaybackStatus -eq 'Playing' -and -not $script:FocusMusicIds.ContainsKey([string]$s.SourceAppUserModelId) -and -not (Test-MusicPlayer $s)) { return $true }
    }
    $false
}
function Test-Watching([double]$idle) {
    if ($idle -gt 2 * 3600) { return $false }
    if ($script:Headless) { return [bool]$script:FakeWatching }
    if (([DateTime]::UtcNow - $script:WatchingAt).TotalSeconds -ge 10) {
        $script:WatchingAt = [DateTime]::UtcNow; $script:WatchingLast = $false
        try {
            if ($script:MediaReady -and [SubNative]::ScreenKeptOn()) { $mgr = Get-MediaManager; if ($mgr) { $script:WatchingLast = Test-VideoPlaying @($mgr.GetSessions()) } }
        } catch { Write-Log "watching a video: $_" }
    }
    $script:WatchingLast
}

$script:FolderPaused = $false
function Suspend-Media {
    $script:PausedMedia = @()
    $script:FolderPaused = $false
    if ($script:Headless -or -not $script:S.PauseMedia) { return }
    $music = [bool]$script:S.PauseMusicToo          # off: your music keeps playing through the break
    # Tinop's own music (a folder you chose) is paused directly
    if ($music -and (Test-FolderMusicPlaying)) { try { Set-MediaActed 'pause'; $script:FolderPlayer.Player.Pause(); $script:FolderPaused = $true } catch {} }
    if (-not $script:MediaReady) { return }
    try {
        $mgr = Get-MediaManager
        if (-not $mgr) { return }
        foreach ($s in $mgr.GetSessions()) {
            $id = [string]$s.SourceAppUserModelId
            if ($id -eq $script:OwnMediaId) { continue }                                     # Tinop's own player: handled above
            if ([string]$s.GetPlaybackInfo().PlaybackStatus -ne 'Playing') { continue }
            if (-not $music -and (Test-MusicPlayer $s)) { continue }                          # music keeps playing
            Wait-MediaOp $s.TryPauseAsync() 'pause'
            $script:PausedMedia += $id
        }
    } catch { Write-Log "pause media: $_" }
}
function Resume-Media {
    $ids = @($script:PausedMedia); $script:PausedMedia = @()
    $own = $script:FolderPaused; $script:FolderPaused = $false
    if ($own -and $script:S.ResumeMedia -and $script:FolderPlayer -and -not $script:Headless) { try { Set-MediaActed; $script:FolderPlayer.Player.Play() } catch {} }
    if ($script:Headless -or $ids.Count -eq 0 -or -not $script:S.ResumeMedia -or -not $script:MediaReady) { return }
    try {
        $mgr = Get-MediaManager
        if (-not $mgr) { return }
        foreach ($s in $mgr.GetSessions()) {
            if ($ids -contains [string]$s.SourceAppUserModelId -and [string]$s.GetPlaybackInfo().PlaybackStatus -eq 'Paused') { Wait-MediaOp $s.TryPlayAsync() }
        }
    } catch { Write-Log "resume media: $_" }
}

# ---- did you pause your music yourself? Then focus music leaves it paused (for the rest of the day).
# Every 5 seconds Tinop notes which players are playing. Music that goes from playing to paused without Tinop doing
# it (no break pause, no button of Tinop's in the last few seconds) was paused by you. Playing music again yourself,
# or "Play now" / "Try it now", clears it; so does a new day.
$script:UserPausedMusic = $false
$script:UserPausedOn = $null
$script:MediaSeen = @{}
$script:MediaWatchAt = [DateTime]::MinValue
function Test-UserPausedMusic { $script:UserPausedMusic -and $script:UserPausedOn -eq (Get-Date).Date }
function Set-UserPausedMusic([bool]$paused) { $script:UserPausedMusic = $paused; $script:UserPausedOn = $(if ($paused) { (Get-Date).Date } else { $null }) }
# $current: player id -> @{ St = playback status; Music = $true/$false, or Session = the player (checked only when
# its status changes, since telling music from video can mean asking the player for its album) }
# A player focus music pressed play on counts as your music, even when Windows can't tell it is music (a YouTube
# Music song with no album, say): otherwise your pause there goes unnoticed and the next break starts it again.
$script:FocusMusicIds = @{}
function Test-EntryIsMusic($e, [string]$id = '') {
    if ($id -and $script:FocusMusicIds.ContainsKey($id)) { return $true }
    if ($e.ContainsKey('Music')) { [bool]$e.Music } else { Test-MusicPlayer $e.Session }
}
function Update-MusicPauseState([hashtable]$current) {
    $byTinop = ([DateTime]::UtcNow - $script:MediaActAt).TotalSeconds -lt 6 -and $script:MediaActKind -eq 'pause'
    foreach ($id in $current.Keys) {
        $st = [string]$current[$id].St; $was = [string]$script:MediaSeen[$id]
        if ($st -eq $was) { continue }
        if ($st -eq 'Playing') {
            if ([DateTime]::UtcNow -lt $script:MusicLateUntil -and $id -match $script:BrowserPattern) {      # you pressed play on the link Tinop opened
                $script:MusicPlayer = $id; $script:FocusMusicIds[$id] = $true; $script:MusicLateUntil = [DateTime]::MinValue
            }
            if (Test-EntryIsMusic $current[$id] $id) { Set-UserPausedMusic $false }          # music is playing again
        } elseif ($was -eq 'Playing' -and $st -eq 'Paused' -and -not $byTinop -and $script:PausedMedia -notcontains $id) {
            if (Test-EntryIsMusic $current[$id] $id) { Set-UserPausedMusic $true; Write-MusicLog "you paused your music ($id) - it stays paused" }   # you paused it
        }
    }
    $script:MediaSeen = @{}
    foreach ($id in $current.Keys) { $script:MediaSeen[$id] = [string]$current[$id].St }
}
function Watch-Music {
    if ($script:Headless -or -not $script:MediaReady) { return }
    if (([DateTime]::UtcNow - $script:MediaWatchAt).TotalSeconds -lt 5) { return }
    $script:MediaWatchAt = [DateTime]::UtcNow
    $current = @{}
    try {
        $mgr = Get-MediaManager; if (-not $mgr) { return }
        foreach ($s in @($mgr.GetSessions())) {
            $id = [string]$s.SourceAppUserModelId
            if ($id -eq $script:OwnMediaId) { continue }                                     # Tinop's own player: below
            $current[$id] = @{ St = [string]$s.GetPlaybackInfo().PlaybackStatus; Session = $s }
        }
    } catch { return }
    if ($script:FolderPlayer) { $current['tinop-folder'] = @{ St = [string]$script:FolderPlayer.Player.PlaybackSession.PlaybackState; Music = $true } }
    Update-MusicPauseState $current
}

# ---------------------------------------------------------------- focus music
# Starts your music when a focus session begins: opens what you chose (a Spotify / YouTube / Apple Music link,
# a song, a playlist file, a music folder or a music app) and presses play once the player is ready.
# With nothing chosen it carries on with whatever you played last. It never touches music that is already playing.
$script:MusicWhen = [ordered]@{
    login  = 'Once, when my laptop starts'
    every  = 'When I start work and after every break'
    start  = 'Only when I start work'
    manual = 'Only when I ask (tray menu: Focus music > Play now)'
}
$script:AudioExt = @('.mp3', '.m4a', '.aac', '.wav', '.flac', '.wma', '.ogg', '.opus')
$script:MusicRequests = [System.Collections.ArrayList]::new()   # what asked for music (read by the self-test)
$script:MusicArmed = $true      # the next moment you are at the PC counts as starting work
$script:Music = $null
$script:MusicTimer = $null
$script:MusicOpened = $null     # what Tinop last opened (and on which day), so it is resumed rather than opened again
$script:MusicOpenedOn = $null
$script:MusicPlayer = ''        # the player that played what Tinop opened (a browser, when there is no app for the link)
$script:MusicLateUntil = [DateTime]::MinValue      # until then: a browser that starts playing is playing the link Tinop opened
function Test-OpenedToday([string]$target) { $script:MusicOpened -eq $target -and $script:MusicOpenedOn -eq (Get-Date).Date }

# Every focus-music decision goes in music.log (kept under 200 KB), so "why did my music start?" has an answer.
$script:MusicLogLines = [System.Collections.ArrayList]::new()   # (the self-test reads these)
function Write-MusicLog([string]$msg) {
    if ($script:Headless) { [void]$script:MusicLogLines.Add($msg); return }
    try {
        $p = Join-Path $DataDir 'music.log'
        if ((Test-Path $p) -and (Get-Item $p).Length -gt 200KB) { Move-Item $p (Join-Path $DataDir 'music.old.log') -Force }
        Add-LogLine $p $msg
    } catch {}
}

# ---- 'Once, when my laptop starts': music plays by itself once, when Tinop starts with Windows (you turned the
# laptop on, restarted it, or signed in), within 30 minutes of that. Never again by itself until the next start:
# not after a break, not after you were away, not when you close a full-screen app, not after sleep.
$script:TinopStartedAt = Get-Date
$script:LoginMusicDone = $false
$script:WithWindows = $null
function Test-StartedWithWindows {
    if ($script:Headless) { return [bool]$script:FakeWithWindows }
    if ($null -eq $script:WithWindows) {
        $script:WithWindows = $false
        try {   # Windows starts Explorer when you sign in; Tinop starts a few seconds later from the Startup folder
            $me = (Get-Process -Id $PID).StartTime
            $ex = @(Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.StartTime } | Sort-Object StartTime)[0]
            if ($ex) { $gap = ($me - $ex.StartTime).TotalMinutes; $script:WithWindows = $gap -ge -1 -and $gap -le 10 }
        } catch {}
    }
    $script:WithWindows
}
# Why music won't play by itself now in this mode ('' = it may). Uses up the one chance.
function Get-LoginMusicBlock {
    if ($script:LoginMusicDone) { return 'it already had its one chance since the laptop started' }
    $script:LoginMusicDone = $true
    if (-not (Test-StartedWithWindows)) { return "Tinop wasn't started with Windows (it was restarted by hand)" }
    if (((Get-Date) - $script:TinopStartedAt).TotalMinutes -gt 30) { return 'more than 30 min after the laptop started' }
    ''
}

# ---- is your music app already open? Then Tinop never opens a second copy of it.
# Is this player your music? By its id, or because it is the browser that plays the link Tinop opened today. YouTube Music
# can also be open in an ordinary tab: while a window shows it, a browser that names an album is playing it (a video
# doesn't name one).
function Test-IsMyPlayer($session, $m, [bool]$ytOpen) {
    $id = [string]$session.SourceAppUserModelId
    ($m.Keyword -and $id -match $m.Keyword) -or ($id -eq $script:MusicPlayer -and (Test-OpenedToday $m.Target)) -or
        ($ytOpen -and $id -match $script:BrowserPattern -and [bool](Get-MediaAlbum $session))
}
# The paused player to press play on, if any. Only your music: never a voice recording, a chat or a video you had paused.
function Select-MusicPlayer($paused, $m, [bool]$ytOpen) {
    if ($m.Target.Trim()) { return $paused | Where-Object { Test-IsMyPlayer $_ $m $ytOpen } | Select-Object -First 1 }
    $pick = $paused | Where-Object { Test-MusicPlayer $_ } | Select-Object -First 1          # nothing chosen: the music you played last
    if (-not $pick -and $m.Why -in 'manual', 'try') { $pick = $paused | Where-Object { [string]$_.SourceAppUserModelId -match $script:BrowserPattern } | Select-Object -First 1 }   # (a video only when you ask)
    $pick
}
# The window of the YouTube Music app (how it works: MusicWindow in Native.ps1; the self-test puts its own in place of these).
function Find-MusicWindow { [MusicWindow]::Find('YouTube Music') }
function Test-MusicWindow([long]$h) { [MusicWindow]::Exists($h) }
function Test-MusicOutOfSight([long]$h) { [MusicWindow]::OutOfSight($h) }
function Show-MusicCorner([long]$h) { [MusicWindow]::ShowCorner($h) }
function Restore-MusicWindow { [MusicWindow]::PutBack() }
function Test-MusicAppOpen([string]$target) {
    if ($script:Headless) { return [bool]$script:FakeMusicAppOpen }
    $t = $target.Trim().Trim('"')
    try {
        if ($t -match 'music\.youtube\.com' -or $t -match 'YouTube Music[^\\]*\.lnk$') { return [bool](@([MusicWindow]::Titles()) -match 'YouTube Music').Count }
        if ($t -match '^spotify:' -or $t -match '^(https?://)?open\.spotify\.com/') { return [bool](Get-Process -Name Spotify -ErrorAction SilentlyContinue) }
        if ($t -match '\.exe$') { return [bool](Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($t)) -ErrorAction SilentlyContinue) }
    } catch {}
    $false
}

# A pattern that picks out the player in Windows' media controls, so an app that is already open is resumed, not reopened.
function Get-MusicKeyword([string]$target) {
    $t = $target.Trim().Trim('"')
    if (-not $t) { return '' }
    if ($t -match '^spotify:' -or $t -match '^(https?://)?open\.spotify\.com/') { return 'spotify' }
    if ($t -match '^https?://music\.youtube\.com/') { $app = Find-YtMusicApp; if ($app) { return Get-AppIdPattern $app.AppId } }
    if ($t -match '^https?:') { return '' }
    if ($t -match '\.lnk$' -and (Test-Path -LiteralPath $t)) {   # a shortcut to an app installed from Chrome/Edge
        try { $a = (New-Object -ComObject WScript.Shell).CreateShortcut($t).Arguments; if ($a -match '--app-id=([a-p]{32})') { return Get-AppIdPattern $Matches[1] } } catch {}
    }
    if ($t -match '^([a-z][a-z0-9+.-]+):' -and $t -notmatch '^[a-z]:[\\/]') { return [regex]::Escape($Matches[1]) }
    if ($t -match '\.(exe|lnk)$') { return [regex]::Escape([IO.Path]::GetFileNameWithoutExtension($t)) }
    ''
}
# Chrome lists an installed app in the media controls under a shortened id - the first 5 and last 10 letters of
# its app id (e.g. Chrome._crx_cinhiknlkffjgod.UserData.Profile3 for YouTube Music) - so match either form.
function Get-AppIdPattern([string]$appId) { '{0}[a-p]*{1}' -f $appId.Substring(0, 5), $appId.Substring($appId.Length - 10) }
# Is there an app that opens links like 'spotify:...'? (An uninstalled app can leave its link type behind with nothing to open it.)
function Test-LinkApp([string]$scheme) { [SubNative]::LinkApp($scheme) }
# The YouTube Music app installed from Chrome or Edge ("Install YouTube Music"), if there is one:
# @{ File = chrome_proxy.exe; Args = '--profile-directory=... --app-id=...'; AppId }. Looked up again every 10 minutes.
$script:YtMusicApp = $null
$script:YtMusicAppAt = [DateTime]::MinValue
function Find-YtMusicApp {
    if (([DateTime]::UtcNow - $script:YtMusicAppAt).TotalMinutes -lt 10) { return $script:YtMusicApp }
    $script:YtMusicAppAt = [DateTime]::UtcNow; $script:YtMusicApp = $null
    try {
        $sh = New-Object -ComObject WScript.Shell
        foreach ($d in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
            foreach ($f in @(Get-ChildItem -LiteralPath $d -Filter 'YouTube Music*.lnk' -Recurse -ErrorAction SilentlyContinue)) {
                $l = $sh.CreateShortcut($f.FullName)
                if ($l.Arguments -match '--app-id=([a-p]{32})' -and $l.TargetPath -and (Test-Path -LiteralPath $l.TargetPath)) {
                    $script:YtMusicApp = @{ File = $l.TargetPath; Args = $l.Arguments.Trim(); AppId = $Matches[1] }
                    return $script:YtMusicApp
                }
            }
        }
    } catch { Write-Log "youtube music app: $_" }
    $null
}
# A link to one particular playlist, album or song (rather than just an app).
function Test-SpecificMusic([string]$target) {
    $t = $target.Trim().Trim('"')
    ($t -match '^https?://') -or ($t -match '^spotify:(?:user:[^:]+:)?(track|album|playlist|artist|show|episode):')
}
# What actually gets opened:
# - a Spotify link goes straight to the Spotify app (when it is installed), with ':play' so the playlist starts by itself
# - a YouTube / YouTube Music playlist page becomes its 'watch' link, which starts playing the first song
# (a folder of music is played by Tinop itself - see Start-FolderMusic)
function Resolve-MusicTarget([string]$target) {
    $t = $target.Trim().Trim('"')
    if (-not $t) { return '' }
    if ($t -match '^(?:https?://)?open\.spotify\.com/(?:intl-[a-z-]+/)?(?:embed/)?(track|album|playlist|artist|show|episode)/([A-Za-z0-9]+)' -and
        (Test-LinkApp 'spotify')) {
        $t = 'spotify:{0}:{1}' -f $Matches[1], $Matches[2]
    }
    if ($t -match '^spotify:(?:user:[^:]+:)?(playlist|album|artist|show):[A-Za-z0-9]+$') { return $t + ':play' }
    if ($t -match '^spotify:') { return $t }
    if ($t -match '^(https?://(?:www\.|m\.|music\.)?youtube\.com)/playlist\?(.+)$') { $t = $Matches[1] + '/watch?' + $Matches[2] }
    # YouTube Music links open in the YouTube Music app when it's installed from Chrome/Edge, not in a browser tab
    if ($t -match '^https?://music\.youtube\.com/') {
        $app = Find-YtMusicApp
        if ($app) { return @{ File = $app.File; Args = '{0} --app-launch-url-for-shortcuts-menu-item="{1}"' -f $app.Args, $t } }
    }
    $t
}

# ---- a folder of music: Tinop plays it itself, with Windows' own player engine.
# (Opening a playlist file in the Media Player app fails for songs outside the Music folder - it isn't allowed to read them.)
# It shows up in Windows' media controls like any player, so the keyboard's media keys, the volume pop-up and
# the break pause/resume all work with it.
$script:FolderPlayer = $null    # @{ Player; List; Folder; Count; Names }
$script:OwnMediaId = try { [IO.Path]::GetFileName((Get-Process -Id $PID).Path) } catch { 'powershell.exe' }   # how Windows lists Tinop's player
# Music on this PC that Tinop plays itself: a folder, a song, or a playlist file (.m3u / .m3u8).
function Test-MusicFolder([string]$target) {
    $t = $target.Trim().Trim('"')
    if (-not $t -or $t -match '^[a-z][a-z0-9+.-]+:(?![\\/])') { return $false }
    if (Test-Path -LiteralPath $t -PathType Container) { return $true }
    $ext = [IO.Path]::GetExtension($t).ToLowerInvariant()
    ($script:AudioExt -contains $ext -or $ext -in '.m3u', '.m3u8') -and (Test-Path -LiteralPath $t -PathType Leaf)
}
# The songs to play, shuffled ('._' files and __MACOSX folders are Mac zip leftovers, not songs).
function Get-MusicFiles([string]$source, [int]$max = 500) {
    $source = $source.Trim().Trim('"')
    $isSong = { param($p) $script:AudioExt -contains [IO.Path]::GetExtension($p).ToLowerInvariant() -and (Split-Path $p -Leaf) -notlike '._*' -and $p -notlike '*\__MACOSX\*' }
    if (Test-Path -LiteralPath $source -PathType Container) {
        $files = @(Get-ChildItem -LiteralPath $source -File -Recurse -ErrorAction SilentlyContinue | Where-Object { & $isSong $_.FullName } |
            Select-Object -First 5000 | ForEach-Object { $_.FullName })
    } elseif ([IO.Path]::GetExtension($source).ToLowerInvariant() -in '.m3u', '.m3u8') {
        # a playlist file: one song per line, paths may be relative to the playlist
        $dir = Split-Path $source -Parent
        $files = @(Get-Content -LiteralPath $source -Encoding UTF8 -ErrorAction SilentlyContinue | ForEach-Object { $_.Trim() } |
            Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object {
                $p = $_; if ($p -match '^file:///') { $p = ([uri]$p).LocalPath }
                if (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path $dir $p }
                if ((& $isSong $p) -and (Test-Path -LiteralPath $p -PathType Leaf)) { $p }
            })
    } else {
        $files = @($source | Where-Object { (& $isSong $_) -and (Test-Path -LiteralPath $_ -PathType Leaf) })
    }
    @($files | Sort-Object { Get-Random } | Select-Object -First $max)
}
function Start-FolderMusic([string]$folder, [switch]$Fresh) {
    $folder = $folder.Trim().Trim('"')
    $fp = $script:FolderPlayer
    if (-not $Fresh -and $fp -and $fp.Folder -eq $folder) { Set-MediaActed; $fp.Player.Play(); return $true }   # carry on where it was
    $songs = @(Get-MusicFiles $folder)
    if ($songs.Count -eq 0) { return $false }
    Stop-FolderMusic
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Media.Playback.MediaPlayer, Windows.Media.Playback, ContentType = WindowsRuntime]
    $null = [Windows.Media.Playback.MediaPlaybackList, Windows.Media.Playback, ContentType = WindowsRuntime]
    $null = [Windows.Media.Core.MediaSource, Windows.Media.Core, ContentType = WindowsRuntime]
    $add = [System.Collections.Generic.ICollection[Windows.Media.Playback.MediaPlaybackItem]].GetMethod('Add')   # PowerShell can't call .Add on it directly
    $list = [Windows.Media.Playback.MediaPlaybackList]::new()
    foreach ($s in $songs) {
        $item = [Windows.Media.Playback.MediaPlaybackItem]::new([Windows.Media.Core.MediaSource]::CreateFromUri([Uri]::new($s)))
        try {   # the song name shown in Windows' media controls
            $p = $item.GetDisplayProperties(); $p.Type = 'Music'
            $p.MusicProperties.Title = [IO.Path]::GetFileNameWithoutExtension($s); $p.MusicProperties.AlbumTitle = 'Tinop focus music'
            $item.ApplyDisplayProperties($p)
        } catch {}
        [void]$add.Invoke($list.Items, @($item))
    }
    $list.ShuffleEnabled = ($songs.Count -gt 1); $list.AutoRepeatEnabled = $true
    $mp = [Windows.Media.Playback.MediaPlayer]::new()
    $mp.Volume = [Math]::Max(0, [Math]::Min(100, [int]$script:S.FocusMusicVolume)) / 100.0   # its own volume, separate from Tinop's sounds
    $mp.Source = $list
    Set-MediaActed; $mp.Play()
    $script:FolderPlayer = @{ Player = $mp; List = $list; Folder = $folder; Count = $songs.Count; Names = $songs }
    $true
}
function Set-FolderMusicVolume([int]$v) {
    if ($script:FolderPlayer) { try { $script:FolderPlayer.Player.Volume = [Math]::Max(0, [Math]::Min(100, $v)) / 100.0 } catch {} }
}
function Test-FolderMusicPlaying { $script:FolderPlayer -and [string]$script:FolderPlayer.Player.PlaybackSession.PlaybackState -eq 'Playing' }
function Get-FolderSongName {
    $fp = $script:FolderPlayer; if (-not $fp) { return '' }
    try { $i = [int64]$fp.List.CurrentItemIndex; if ($i -ge 0 -and $i -lt $fp.Count) { return [IO.Path]::GetFileNameWithoutExtension($fp.Names[$i]) } } catch {}
    ''
}
function Stop-FolderMusic {
    if (-not $script:FolderPlayer) { return }
    try { Set-MediaActed 'pause'; $script:FolderPlayer.Player.Pause(); $script:FolderPlayer.Player.Dispose() } catch {}
    $script:FolderPlayer = $null; $script:FolderPaused = $false
}
# why: 'start' (you started work), 'break' (a break ended), 'manual' (tray menu) or 'try' (Settings button)
function Request-FocusMusic([string]$why, [string]$target = $null, [string]$start = $null) {
    if ($why -ne 'manual' -and $why -ne 'try') {
        if (-not $script:S.FocusMusicOn) { return }
        if ($script:PausedUntil) { Write-MusicLog "${why}: not playing - Tinop is turned off for a while"; return }
        $when = [string]$script:S.FocusMusicWhen
        if ($when -eq 'manual') { Write-MusicLog "${why}: not playing - set to play only when you ask"; return }
        if ($why -eq 'break' -and $when -ne 'every') { Write-MusicLog "break: not playing - set to '$($script:MusicWhen[$when])'"; return }
        if ($when -eq 'login') {
            if ($why -ne 'start') { Write-MusicLog "${why}: not playing - set to play only when the laptop starts"; return }
            $block = Get-LoginMusicBlock
            if ($block) { Write-MusicLog "start: not playing - $block"; return }
        }
    }
    # music you paused yourself today stays paused: only you (Play now / Try it now) start it again
    if ($why -in 'start', 'break' -and (Test-UserPausedMusic)) { $script:MusicSkipped = $why; Write-MusicLog "${why}: not playing - you paused your music"; return }
    if ($why -in 'manual', 'try') { Set-UserPausedMusic $false }
    if ($why -in 'start', 'break' -and $script:Music -and $script:Music.Launched) { Write-MusicLog "${why}: still waiting for your music to start"; return }
    # (a [string] parameter turns $null into '', so check whether one was given at all)
    if (-not $PSBoundParameters.ContainsKey('target')) { $target = [string]$script:S.FocusMusic }
    [void]$script:MusicRequests.Add($why); $script:LastMusicTarget = $target
    Write-MusicLog "${why}: starting your music ($(Get-MusicKind $target))"
    if ($script:Headless) { return }
    if (-not $start) { $start = [string]$script:S.FocusMusicStart }
    $script:Music = @{ Why = $why; Target = $target; Start = $start; Keyword = (Get-MusicKeyword $target); Tries = 0; Presses = 0; Launched = $false; Before = @() }
    if (-not $script:MusicTimer) {
        $script:MusicTimer = [System.Windows.Forms.Timer]::new(); $script:MusicTimer.Interval = 1500
        $script:MusicTimer.add_Tick({ try { Step-FocusMusic } catch { Stop-MusicWait; Write-Log "focus music: $_" } })
    }
    $script:MusicTimer.Stop(); $script:MusicTimer.Start()
}
# A note about focus music: quiet during Do not disturb, unless you asked for the music just now.
function Show-MusicNote($m, [string]$title, [string]$text, [int]$seconds) { Show-Toast $title $text $seconds -ByItself:($m.Why -notin 'manual', 'try') }
# The wait for your music is over.
function Stop-MusicWait([string]$log = '') {
    if ($script:MusicTimer) { $script:MusicTimer.Stop() }
    $script:Music = $null; Restore-MusicWindow
    if ($log) { Write-MusicLog $log }
}
function Start-MusicPlayer($session, $m) {
    $id = [string]$session.SourceAppUserModelId; $m.Presses++
    if (-not $m.Keyword -or $id -match $m.Keyword) { $script:FocusMusicIds[$id] = $true }
    Write-MusicLog "  pressed play on $id"; Wait-MediaOp $session.TryPlayAsync()             # (the next step checks that it really plays)
}
# Your music app is open but has nothing to press play on (YouTube Music shows no player until a song is loaded).
function Stop-NothingToPlay($m) {
    Stop-MusicWait '  your music app is already open with nothing to play - not opening another'
    if ($m.Why -eq 'manual') { Show-Toast 'Focus music' 'Your music is already open - press play there.' 8 }
}
# YouTube Music doesn't start while its window is out of sight, behind the one you're working in. So a few seconds after
# it opened, a corner of it shows until it plays. Returns $false if you closed the window.
function Step-MusicWindow($m) {
    if (-not $m.Window) { $m.Window = Find-MusicWindow; if (-not $m.Window) { return $true } }     # (not there yet)
    if (-not (Test-MusicWindow $m.Window)) { return $false }
    $m.Seen++
    if ($m.Corner) { if ([MusicWindow]::YouWentToIt()) { Restore-MusicWindow } }                   # it's all yours
    elseif ($m.Seen -ge 3 -and -not (Get-BusyReason) -and (Test-MusicOutOfSight $m.Window) -and (Show-MusicCorner $m.Window)) {
        $m.Corner = $true; Write-MusicLog '  its window is behind others - a corner of it shows until it plays'
    }
    $true
}
# Runs every 1.5 s after a request: for up to 30 s, or 90 s once something was opened (a laptop that has just started is slow).
function Step-FocusMusic {
    $m = $script:Music
    $m.Tries++
    if ($m.Why -in 'start', 'break' -and (Test-UserPausedMusic)) { Stop-MusicWait '  stopped - you paused it'; return }   # you paused it meanwhile: leave it
    $mgr = $null; $sessions = @()
    if ($script:MediaReady) { $mgr = Get-MediaManager; if ($mgr) { $sessions = @($mgr.GetSessions()) } }
    $playing = @($sessions | Where-Object { [string]$_.GetPlaybackInfo().PlaybackStatus -eq 'Playing' } | ForEach-Object { [string]$_.SourceAppUserModelId })
    if ($playing.Count -or (Test-FolderMusicPlaying)) {
        if ($m.Launched -and $playing.Count -and ($m.Web -or -not $m.Keyword)) {   # next time, carry on there rather than open it again (an app is known by its id)
            $script:MusicPlayer = @(@($playing | Where-Object { $m.Before -notcontains $_ }) + $playing)[0]
            if (-not $m.Keyword) { $script:FocusMusicIds[$script:MusicPlayer] = $true }
        }
        $who = $playing -join ', '
        Stop-MusicWait $(if ($m.Presses -or $m.Launched) { "  playing now ($who)" } else { "  something is already playing ($who) - left alone" })
        return
    }
    if ($m.Presses -ge 3 -or $m.Tries -gt $(if ($m.AlreadyOpen) { 12 } elseif ($m.Launched) { 60 } else { 20 })) {
        if ($m.AlreadyOpen) { Stop-NothingToPlay $m; return }
        Stop-MusicWait '  gave up - it never started playing'
        # opened it, but it never started (e.g. Spotify's web player): say so, rather than leave you wondering
        if ($m.Launched) {
            if ($m.Web) { $script:MediaSeen = @{}; $script:MusicLateUntil = [DateTime]::UtcNow.AddMinutes(10) }     # (nothing plays now: whatever does later has just started)
            Show-MusicNote $m 'Focus music is open' "It didn't start by itself - press play there. After that, Tinop carries on with it." 10
        }
        return
    }
    if (Test-MusicFolder $m.Target) {
        # a folder: Tinop plays it. A fresh shuffle at the first focus session of the day (or when trying it),
        # after that it carries on where it was.
        Stop-MusicWait
        $fresh = $m.Why -eq 'try' -or ($m.Start -ne 'resume' -and -not (Test-OpenedToday $m.Target))
        if (Start-FolderMusic $m.Target -Fresh:$fresh) { $script:MusicOpened = $m.Target; $script:MusicOpenedOn = (Get-Date).Date; Write-MusicLog '  playing your music folder' }
        else { Show-MusicNote $m 'Focus music' "Tinop couldn't find any songs there. Check it in Settings > Focus music." 8 }
        return
    }
    $any = -not $m.Target.Trim()                                                                  # nothing chosen: whatever you played last
    $ytOpen = $m.Target -match 'music\.youtube\.com' -and (Test-MusicAppOpen $m.Target)
    if (-not $m.Launched) {
        # A playlist is opened fresh the first time each day (or when trying it). After that Tinop carries on where it is
        # (same app or browser tab) instead of going back to the first song after every break. An app is just carried on with.
        if ($any -or $m.Start -eq 'resume' -or -not (Test-SpecificMusic $m.Target) -or ($m.Why -ne 'try' -and (Test-OpenedToday $m.Target))) {
            $last = $(if ($mgr) { $mgr.GetCurrentSession() })                                     # (what Windows' own play button would start comes first)
            $pick = Select-MusicPlayer @(@($last) + $sessions | Where-Object { $_ }) $m $ytOpen
            if ($pick) { Start-MusicPlayer $pick $m; return }
        }
        if ($any) {
            Stop-MusicWait '  no music to carry on with'
            if ($m.Why -in 'manual', 'try') { Show-Toast 'Focus music' 'Nothing to carry on with yet. Choose your music in Settings > Focus music.' 8 }
            return
        }
        $m.Before = @($sessions | ForEach-Object { [string]$_.SourceAppUserModelId })
        if ($m.Why -ne 'try' -and (Test-MusicAppOpen $m.Target)) {
            # Already open: never open a second copy. Out of sight it may just never have had the chance to start.
            if ($ytOpen) { $m.Window = Find-MusicWindow }
            if (-not $m.Window -or -not (Test-MusicOutOfSight $m.Window)) { Stop-NothingToPlay $m; return }
            $m.Launched = $true; $m.AlreadyOpen = $true; $m.App = $true; $m.Seen = 2
        } else {
            $launch = Resolve-MusicTarget $m.Target
            if (-not $launch) { Stop-MusicWait; return }
            try {
                if ($launch -is [hashtable]) { Start-Process -FilePath $launch.File -ArgumentList $launch.Args -ErrorAction Stop }   # an app with a link to open
                else { Start-Process -FilePath $launch -ErrorAction Stop }
            }
            catch { Stop-MusicWait; Show-MusicNote $m 'Focus music' ("Tinop couldn't open your music. Check it in Settings > Focus music.") 8; Write-Log "focus music open: $_"; return }
            $m.Launched = $true; $m.App = $launch -is [hashtable]; $m.Web = "$launch" -match '^https?:'; $script:MusicOpened = $m.Target; $script:MusicOpenedOn = (Get-Date).Date
            Write-MusicLog "  opened $(if ($m.App) { 'the app' } else { 'it' })"
            return
        }
    }
    if ($m.App -and -not (Step-MusicWindow $m)) { Stop-MusicWait '  stopped - you closed it'; return }
    # press play on its player once that shows up: your app's, or a new one (never something you had paused before)
    $pick = $sessions | Where-Object {
        $id = [string]$_.SourceAppUserModelId
        (Test-IsMyPlayer $_ $m $ytOpen) -or ($m.Before -notcontains $id -and ($id -match $script:BrowserPattern -or (Test-MusicPlayer $_)))
    } | Select-Object -First 1
    # (Spotify starts a ':play' link by itself, so give it longer before pressing play for it)
    if ($pick -and $m.Tries -ge $(if ($m.Keyword -eq 'spotify') { 6 } else { 3 })) { Start-MusicPlayer $pick $m }
}
# Which of the three choices in the Focus music window a saved setting is: 'local', 'link' or 'last'.
function Get-MusicKind([string]$target) {
    $t = $target.Trim().Trim('"')
    if (-not $t) { return 'last' }
    if ($t -match '^[a-z]:[\\/]' -or $t.StartsWith('\\')) { return 'local' }   # a path on this PC (even if it's missing right now)
    'link'
}
# What will honestly happen with this link, in one line, for the Focus music window.
function Get-MusicLinkHint([string]$link) {
    $t = $link.Trim().Trim('"')
    if (-not $t) { return 'Paste a playlist link: in the app or website, Share > Copy link.' }
    if ($t -match '^https?://music\.youtube\.com/') {
        if (Find-YtMusicApp) { return 'Opens in your YouTube Music app and starts playing by itself.' }
        return 'Opens YouTube Music in your browser; it usually starts by itself.'
    }
    if ($t -match '^https?://(www\.|m\.)?(youtube\.com|youtu\.be)/') { return 'Opens in your browser; YouTube usually starts by itself.' }
    if ($t -match '^spotify:' -or $t -match '^(https?://)?open\.spotify\.com/') {
        if (Test-LinkApp 'spotify') { return 'Opens in the Spotify app and asks it to start the playlist.' }
        return "Opens Spotify in your browser - it won't start by itself, so you'll need to press play there."
    }
    if ($t -match '^https?://') { return "Opens it in your browser. It may not start by itself; if not, press play there once." }
    "Opens it. If it doesn't start by itself, press play there once."
}
# Can this link work at all? A web address, one of Spotify's without https://, or an app's own link (spotify:...).
function Test-MusicLink([string]$link) {
    $t = $link.Trim().Trim('"'); $u = $null
    if ($t -match '\s') { return $false }
    if ($t -match '^https?:') { return [uri]::TryCreate($t, 'Absolute', [ref]$u) -and [bool]$u.Host }
    $t -match '^open\.spotify\.com/\w' -or $t -match '^[a-z][a-z0-9+.-]+:\S'
}
# What a choice under "When" means, for the Focus music window.
function Get-MusicWhenHint([string]$when) {
    switch ($when) {
        'login' { 'Plays once, after you turn on or restart the laptop. For more: tray menu, Focus music > Play now.' }
        'manual' { 'Tinop never starts it by itself.' }
        default { 'Starting work: Tinop starting, turning back on, or you coming back after being away. Music that is already playing is left alone.' }
    }
}
function Get-MusicSummary {
    if (-not $script:S.FocusMusicOn) { return 'Off' }
    $t = ([string]$script:S.FocusMusic).Trim().Trim('"')
    $what = $(if (-not $t) { 'whatever you played last' }
        elseif ($t -match 'spotify') { 'Spotify' }
        elseif ($t -match 'music\.youtube\.com') { $(if (Find-YtMusicApp) { 'YouTube Music app' } else { 'YouTube Music' }) }
        elseif ($t -match 'youtube\.com|youtu\.be') { 'YouTube' }
        elseif ($t -match 'music\.apple\.com') { 'Apple Music' }
        elseif ($t -match '^https?:') { $u = $null; if ([uri]::TryCreate($t, 'Absolute', [ref]$u) -and $u.Host) { $u.Host } else { 'a link that looks broken' } }
        else { ($t.TrimEnd('\', '/') -split '[\\/]')[-1] })                                      # (not Split-Path: it fails when the drive isn't there)
    if ($what.Length -gt 34) { $what = $what.Substring(0, 33) + '...' }
    $when = $(switch ([string]$script:S.FocusMusicWhen) { 'login' { 'once when your laptop starts' } 'start' { 'when you start work' } 'manual' { 'when you ask' } default { 'at work start and after breaks' } })
    "On - $what, $when"
}
