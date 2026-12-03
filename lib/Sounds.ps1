# Tinop - Sounds.ps1
# Tinop's own sounds: made once into the data folder, then played.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- sounds
# Tinop's own sounds are synthesised once into the data folder, then played through WPF's MediaPlayer,
# which (unlike SoundPlayer) can play several at once - so the tick doesn't cut off a chime.
$SoundDir = Join-Path $DataDir 'sounds'
$script:SoundNames = @('tick', 'tock', 'wood1', 'wood2', 'heart', 'drip', 'metro', 'metroA', 'soft', 'pop', 'whoosh', 'chime1', 'chime2', 'chime3', 'chime4', 'ding', 'backon', 'done')
# The countdown sounds you can choose from: setting value -> name shown in Settings
$script:TickStyles = [ordered]@{ clock = 'Clock tick-tock'; wood = 'Wood block'; heart = 'Heartbeat'; drip = 'Water drop'; metro = 'Metronome'; soft = 'Soft pulse'; none = 'No sound' }
function Initialize-Sounds {
    $marker = Join-Path $SoundDir 'version.txt'
    if (-not (Test-Path $marker) -or (Get-Content $marker -Raw).Trim() -ne '2') {
        [Sfx]::WriteAll($SoundDir)
        Set-Content -Path $marker -Value '2'
    }
    $script:Players = @{}
    if ($script:Headless) { return }
    try {
        Add-Type -AssemblyName PresentationCore
        foreach ($n in $script:SoundNames) {
            $mp = New-Object System.Windows.Media.MediaPlayer
            $mp.Open([Uri](Join-Path $SoundDir "$n.wav"))
            $script:Players[$n] = $mp
        }
    } catch {
        Write-Log "media player unavailable, using simple sound: $_"
        $script:Players = @{}
    }
}
# Very short sounds (ticks, clicks, pops) are lost in MediaPlayer's start-up delay, so they go through
# the instant SoundPlayer instead, with the volume baked into an in-memory copy of the file.
$script:ShortSounds = @('tick', 'tock', 'wood1', 'wood2', 'heart', 'drip', 'metro', 'metroA', 'soft', 'pop')
$script:WavCache = @{}
function Play-Short([string]$name, [double]$v) {
    $key = '{0}|{1:0.00}' -f $name, $v
    if (-not $script:WavCache.ContainsKey($key)) {
        $script:WavCache[$key] = [Sfx]::Scale([IO.File]::ReadAllBytes((Join-Path $SoundDir "$name.wav")), $v)
    }
    $script:ShortPlayer = [System.Media.SoundPlayer]::new([IO.MemoryStream]::new([byte[]]$script:WavCache[$key]))
    $script:ShortPlayer.Play()
}
function Play-Sfx([string]$name, [double]$vol = 1.0) {
    if (-not $script:S.Sound -or $script:Headless) { return }
    if ($name -ne 'pop' -and -not $script:SettingsOpen -and (Test-QuietNow)) { return }   # Do not disturb: quiet (a button's click still sounds)
    $v = [Math]::Max(0, [Math]::Min(1, $vol * [double]$script:S.Volume / 100))
    try {
        if ($script:ShortSounds -contains $name) { Play-Short $name $v; return }
        $mp = $script:Players[$name]
        if ($mp) { $mp.Stop(); $mp.Volume = $v; $mp.Position = [TimeSpan]::Zero; $mp.Play() }
        else { $sp = [System.Media.SoundPlayer]::new((Join-Path $SoundDir "$name.wav")); $sp.Play() }
    } catch { Write-Log "sound $name : $_" }
}
$script:TickCount = 0
# One beat of the countdown, in the sound chosen in Settings.
function Play-Tick([string]$style = '') {
    if (-not $style) { $style = [string]$script:S.TickStyle }
    if ($style -eq 'none' -or -not $style) { return }
    $script:TickCount++
    $odd = ($script:TickCount % 2) -eq 1
    switch ($style) {
        'wood'  { Play-Sfx $(if ($odd) { 'wood1' } else { 'wood2' }) 0.75 }
        'heart' { Play-Sfx 'heart' 0.9 }
        'drip'  { Play-Sfx 'drip' 0.75 }
        'metro' { Play-Sfx $(if (($script:TickCount % 4) -eq 1) { 'metroA' } else { 'metro' }) 0.75 }
        'soft'  { Play-Sfx 'soft' 0.85 }
        default { Play-Sfx $(if ($odd) { 'tick' } else { 'tock' }) 0.75 }
    }
}
function Play-Alert { Play-Sfx 'whoosh' 0.7; Play-Sfx ('chime' + (Get-Random -Minimum 1 -Maximum 5)) 1.0 }
function Play-Soft { Play-Sfx 'ding' 0.8 }
function Play-Done { Play-Sfx 'done' 1.0 }
function Play-Pop { Play-Sfx 'pop' 0.5 }
function Stop-Alert { foreach ($n in 'chime1', 'chime2', 'chime3', 'chime4', 'whoosh') { try { if ($script:Players[$n]) { $script:Players[$n].Stop() } } catch {} } }
