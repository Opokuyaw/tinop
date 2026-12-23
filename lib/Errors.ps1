# Tinop - Errors.ps1
# When something goes wrong: it is written down (error.log), Tinop carries on, and if it really can't, it starts
# itself again. Also saves the last minutes when Windows shuts down or you sign out.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

$script:ErrorTimes = @()                          # when the last ones happened
$script:ErrorToldAt = [DateTime]::MinValue        # when you were last told
$script:RestartWanted = $false                    # Tinop should start afresh as soon as that's convenient...
$script:RestartNow = $false                       # ...and now it is closing to do that
$script:CloseReason = ''                          # why Tinop closed, for the log

# Errors nothing else caught, in any window. (Without this, one on the break screen closed Tinop without a trace.)
function Start-ErrorHandling {
    [System.Windows.Forms.Application]::add_ThreadException({ param($s, $e) Invoke-UnexpectedError $e.Exception 'a window' })
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.add_UnhandledException({ param($s, $e) $e.Handled = $true; Invoke-UnexpectedError $e.Exception 'the break screen' })
    [LastWords]::Listen($LogPath)                 # and one that closes Tinop all the same is at least written down
}
function Invoke-UnexpectedError($ex, [string]$where) {
    $now = [DateTime]::UtcNow
    $at = $(if ($ex.ErrorRecord) { ' ' + ($ex.ErrorRecord.InvocationInfo.PositionMessage -replace '\s*\r?\n\s*', ' ') } else { '' })
    Write-Log "unexpected error in ${where}: $($ex.Message)$at"
    $script:ErrorTimes = @($script:ErrorTimes | Where-Object { ($now - $_).TotalSeconds -lt 20 }) + $now
    if ($script:Phase -eq 'Break' -or $script:BreakActive) {
        if ($script:ErrorTimes.Count -lt 3) { return }
        # the break screen itself is broken: close it, so you're never stuck behind it. That break doesn't count.
        try { Close-BreakForms -NoMusic } catch { Write-Log "closing the break screen: $_" }
        $script:BreakActive = $false; $script:Phase = 'Sitting'; Reset-Cycle
        $script:RestartWanted = $true
    }
    if ($script:ErrorTimes.Count -ge 15) { $script:RestartWanted = $true }      # they keep coming
    if (($now - $script:ErrorToldAt).TotalMinutes -ge 60 -and -not (Test-QuietNow)) {
        $script:ErrorToldAt = $now
        Show-Toast 'Tinop hit a problem and carried on' 'Your timer keeps going. What went wrong is written down in error.log.' 10
    }
}
# A break screen or a note that an error stopped half-way through closing would stay in your way: close it now.
function Close-StuckWindows {
    $now = [DateTime]::UtcNow
    if ($script:BreakActive -and $script:BreakFadeOutAt -and ($now - $script:BreakFadeOutAt).TotalSeconds -gt 3) { Write-Log 'the break screen got stuck; closing it'; Close-BreakForms }
    if ($script:ToastForm -and ($now - $script:ToastHideAt).TotalSeconds -gt 3) { try { $script:ToastForm.Close(); $script:ToastForm.Dispose() } catch {}; $script:ToastForm = $null }
}

# Starting again after an error: at most 3 times in an hour, so a problem that stays can't keep Tinop starting over
# and over. (The new Tinop gets the times in the environment variable TINOP_RESTARTS.)
function Get-RestartTimes { @(([string]$env:TINOP_RESTARTS).Split(',') | Where-Object { $_ -match '^\d+$' -and ([DateTime]::UtcNow.Ticks - [long]$_) -lt [TimeSpan]::TicksPerHour }) }
function Test-MayRestart {
    $times = @(Get-RestartTimes)
    if ($times.Count -ge 3) { return $false }
    $env:TINOP_RESTARTS = ($times + [DateTime]::UtcNow.Ticks) -join ','
    $true
}
$last = @(Get-RestartTimes) | Select-Object -Last 1
$script:Restarted = [bool]$last -and ([DateTime]::UtcNow.Ticks - [long]$last) -lt 2 * [TimeSpan]::TicksPerMinute      # did it just do that?
function Invoke-RestartWhenWanted {
    if (-not $script:RestartWanted -or $script:SettingsOpen -or $script:MusicSettingsOpen -or $script:BreakActive) { return }      # (not while you're changing something, or during a break)
    $script:RestartWanted = $false
    if (-not (Test-MayRestart)) { return }
    $script:RestartNow = $true; $script:CloseReason = 'to start again after an error'
    [System.Windows.Forms.Application]::Exit()
}

# Windows asks every program before it shuts down or signs you out, and then tells it that it's happening.
function Start-SessionWatch {
    $script:SessionEnd = [SessionEnd]::new()
    $script:SessionEnd.add_Asked({ Save-Stats; Save-State })
    $script:SessionEnd.add_Ending({ $script:CloseReason = 'Windows is shutting down, or you signed out'; Save-Stats; Write-Log "closed: $($script:CloseReason)" })
}
