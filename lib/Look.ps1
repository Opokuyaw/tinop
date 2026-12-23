# Tinop - Look.ps1
# Where Tinop keeps its files, DPI scaling, fonts, colours, health tips and break activities.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- paths
$script:Headless = [bool]$SmokeTest
if ($SmokeTest) { $DataDir = Join-Path $env:TEMP ('TinopSmoke_' + [guid]::NewGuid().ToString('N')) }
else {
    $DataDir = Join-Path $env:APPDATA 'Tinop'
    # keep settings and stats from when the app was called StandUp Buddy
    $oldData = Join-Path $env:APPDATA 'StandUpBuddy'
    if (-not (Test-Path $DataDir) -and (Test-Path $oldData)) { try { Move-Item $oldData $DataDir } catch { Copy-Item $oldData $DataDir -Recurse } }
}
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$SettingsPath = Join-Path $DataDir 'settings.json'
$StatsPath    = Join-Path $DataDir 'stats.json'
$LogPath      = Join-Path $DataDir 'error.log'
$StatePath    = Join-Path $DataDir 'state.json'
$StartupLnk   = Join-Path ([Environment]::GetFolderPath('Startup')) 'Tinop.lnk'
$Launcher     = Join-Path $ScriptDir 'Tinop.vbs'

# The log (error.log): what went wrong, and when Tinop started and closed. The same line again within a minute is
# counted, not written; and at 200 KB a new log is started (the one before stays as error.old.log).
$script:LogSeen = @{}
# Adds a line to a log, also while something else is reading it (Add-Content gives up then).
function Add-LogLine([string]$path, [string]$text) {
    for ($try = 1; $try -le 4; $try++) {
        try { [IO.File]::AppendAllText($path, ('{0}  {1}' -f (Get-Date -Format s), $text) + "`r`n"); return } catch { Start-Sleep -Milliseconds 30 }
    }
}
function Write-Log([string]$msg) {
    try {
        $now = [DateTime]::UtcNow; $seen = $script:LogSeen[$msg]
        if ($seen -and [Math]::Abs(($now - $seen.At).TotalSeconds) -lt 60) { $seen.More++; return }
        if ($script:LogSeen.Count -ge 200) { $script:LogSeen.Clear() }
        $script:LogSeen[$msg] = @{ At = $now; More = 0 }
        if ($seen.More) { $msg += " (and $($seen.More) more times in between)" }
        if ((Test-Path -LiteralPath $LogPath) -and (Get-Item -LiteralPath $LogPath).Length -gt 200KB) { Move-Item -LiteralPath $LogPath -Destination (Join-Path $DataDir 'error.old.log') -Force }
        Add-LogLine $LogPath $msg
    } catch {}
}

# ---------------------------------------------------------------- look and feel
if (-not $SmokeTest) {
    [void][SubNative]::SetProcessDPIAware()
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
    try { Add-Type -AssemblyName WindowsFormsIntegration } catch {}
}
[System.Windows.Forms.Application]::EnableVisualStyles()
$g0 = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $script:K = $g0.DpiX / 96.0; $g0.Dispose()
function Px([double]$n) { [int][Math]::Round($n * $script:K) }
# Poppins, Tinop's brand font. Tinop carries its own copy (fonts\ next to Tinop.ps1, under the SIL Open Font
# Licence in fonts\OFL.txt) and loads it just for itself, so it looks the same on every PC and nothing is
# installed. Without that folder: an installed Poppins, else the nicest Windows font available.
$script:FontDir = Join-Path $ScriptDir 'fonts'
$script:FontFiles = $null            # Tinop's own fonts, by family name ('Poppins', 'Poppins SemiBold')
$script:FontFamilies = @{}
foreach ($ff in @(Get-ChildItem -LiteralPath $script:FontDir -Filter '*.ttf' -ErrorAction SilentlyContinue)) {
    try {
        if (-not $script:FontFiles) { $script:FontFiles = [System.Drawing.Text.PrivateFontCollection]::new() }
        $script:FontFiles.AddFontFile($ff.FullName)                                   # for the font objects Tinop makes
        [void][SubNative]::AddFontResourceEx($ff.FullName, 0x10, [IntPtr]::Zero)      # and for Windows' drawing of that text
    } catch {}
}
if ($script:FontFiles) { foreach ($fam in $script:FontFiles.Families) { $script:FontFamilies[$fam.Name] = $fam } }
$script:FontNames = @((New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name }) + @($script:FontFamilies.Keys)
function Select-Font([string[]]$choices) { foreach ($c in $choices) { if ($script:FontNames -contains $c) { return $c } }; 'Segoe UI' }
$script:FontBody = Select-Font @('Poppins', 'Segoe UI Variable Text', 'Segoe UI')
$script:FontSemi = Select-Font @('Poppins SemiBold', 'Segoe UI Variable Display Semib', 'Segoe UI Semibold')
# the break screen (WPF) reads fonts straight from a folder: "file:///…/fonts/#Poppins" (its text is XML, where an & in the path is an error)
function Get-FontUri([string]$dir) { [Uri]::new($dir.TrimEnd('\') + '\').AbsoluteUri.Replace('&', '%26') + '#Poppins' }
$script:FontWpf = $(if ($script:FontFamilies.ContainsKey('Poppins')) { Get-FontUri $script:FontDir }
    elseif ($script:FontNames -contains 'Poppins') { 'Poppins' } else { 'Segoe UI' })
# Windows' Settings > Accessibility > Text size makes Tinop's text bigger too.
$script:TextScale = $(if ($SmokeTest) { 1.0 } else { [Math]::Max(1.0, [SubNative]::TextScale()) })
function Fnt([double]$size, [string]$style = 'Regular') {
    $size = [Math]::Max(9.0, $size) * $script:TextScale     # (nothing smaller than 9 pt)
    # Bold text uses the SemiBold cut, which looks softer than full bold.
    $name = $script:FontBody; $st = [System.Drawing.FontStyle]$style
    if ($style -eq 'Bold') { $name = $script:FontSemi; $st = [System.Drawing.FontStyle]::Regular }
    # Tinop's own copy has to be used by its family object: by name, Windows only finds installed fonts
    if ($script:FontFamilies.ContainsKey($name)) { return [System.Drawing.Font]::new($script:FontFamilies[$name], [single]$size, $st) }
    [System.Drawing.Font]::new($name, [single]$size, $st)
}
function Rgb([int]$r, [int]$g, [int]$b) { [System.Drawing.Color]::FromArgb($r, $g, $b) }
function Mix-Color($a, $b, [double]$t) {
    [System.Drawing.Color]::FromArgb([int]($a.R + ($b.R - $a.R) * $t), [int]($a.G + ($b.G - $a.G) * $t), [int]($a.B + ($b.B - $a.B) * $t))
}
function Get-EaseOut([double]$k) { $k = [Math]::Max(0, [Math]::Min(1, $k)); 1 - [Math]::Pow(1 - $k, 3) }

$C_Bg    = Rgb 18 20 26
$C_Panel = Rgb 32 35 43
$C_Text  = Rgb 236 238 242
$C_Muted = Rgb 150 156 168
$C_Track = Rgb 52 56 66
$script:Accents = @((Rgb 52 199 89), (Rgb 10 132 255), (Rgb 255 159 10), (Rgb 191 90 242), (Rgb 255 55 95), (Rgb 100 210 255))

# Logo colors: gold when on, coral red when a break is close, grey when paused.
$LogoGreen  = @((Rgb 248 220 58), (Rgb 232 130 30))
$LogoOrange = @((Rgb 255 150 110), (Rgb 222 64 46))
$LogoGrey   = @((Rgb 210 212 220), (Rgb 128 132 144))

# Different every time, so you don't tune it out. Each names the part of the body it works (A);
# one break after another works a different part.
# What to do on a longer break (every few stand-ups)
$script:LongActivities = @(
    @{ T = 'Go for a short walk - around the house, the office, or outside.'; A = 'legs' },
    @{ T = 'Step outside for some fresh air and daylight.'; A = 'eyes' },
    @{ T = 'Refill your water bottle and drink a full glass while you walk around.'; A = 'legs'; Water = $true },
    @{ T = 'Do a full-body stretch: neck, shoulders, back, hips and legs.'; A = 'back' },
    @{ T = 'Make a cup of tea or coffee - standing up, away from the screen.'; A = 'eyes' },
    @{ T = 'Tidy up a room for a few minutes. Your back and eyes will thank you.'; A = 'back' },
    @{ T = 'Walk up and down the stairs a few times, then rest your eyes on something far away.'; A = 'legs' }
)
$script:Activities = @(
    @{ T = 'Stand up and reach both arms to the ceiling. Hold for 10 seconds.'; A = 'arms' },
    @{ T = 'Walk to the kitchen and drink a glass of water.'; A = 'legs'; Water = $true },
    @{ T = 'Roll your shoulders backwards 10 times, then forwards 10 times.'; A = 'arms' },
    @{ T = 'Do 10 calf raises: up on your toes, then slowly down.'; A = 'legs' },
    @{ T = 'Bend forward towards your toes and take 5 slow breaths.'; A = 'back' },
    @{ T = 'March on the spot for 30 seconds. Knees up!'; A = 'legs' },
    @{ T = 'Look out of a window at something far away and rest your eyes.'; A = 'eyes' },
    @{ T = 'Do 10 slow squats (or stand up and sit down 10 times).'; A = 'legs' },
    @{ T = 'Clasp your hands behind your back and open up your chest.'; A = 'arms' },
    @{ T = 'Twist gently left and right, 5 times each side.'; A = 'back' },
    @{ T = 'Walk around the room twice.'; A = 'legs' },
    @{ T = 'Step one foot forward into a gentle lunge. 20 seconds each side.'; A = 'legs' },
    @{ T = 'Shake out your hands and arms, then stretch your wrists.'; A = 'arms' },
    @{ T = 'Tilt your head ear-to-shoulder, 15 seconds each side.'; A = 'neck' },
    @{ T = 'Stand with your back against a wall: heels, hips, head touching. Hold 20 seconds.'; A = 'back' },
    @{ T = 'If there are stairs nearby, walk up and down one flight.'; A = 'legs' },
    @{ T = 'Put your hands on your lower back and lean back gently. 5 breaths.'; A = 'back' },
    @{ T = 'Stand on one leg for 20 seconds, then switch.'; A = 'legs' }
)
# Picks a break activity that works a different part of the body from the last one.
$script:LastArea = ''
function Select-Activity([switch]$Long) {
    $all = $(if ($Long) { $script:LongActivities } else { $script:Activities })
    $fresh = @($all | Where-Object { $_.A -ne $script:LastArea })
    if (-not $fresh) { $fresh = @($all) }
    $pick = Get-Random -InputObject $fresh
    $script:LastArea = $pick.A
    $pick
}
# Short, practical health tips shown on the break screen, in the heads-up and between breaks.
# General wellbeing advice only - not a replacement for a doctor's.
$script:Tips = @(
    'Try the 20-20-20 rule: every 20 minutes, look at something about 6 metres (20 feet) away for 20 seconds.',
    'Set your screen about an arm''s length away, with the top of it at or just below eye level.',
    'Feet flat on the floor and knees about level with your hips is a good sitting position.',
    'Keep a glass of water on your desk. Seeing it makes it easier to drink through the day.',
    'Short, frequent breaks from sitting matter, even if you also exercise.',
    'Roll your shoulders back and down. Tension often builds up there while you work.',
    'Blink on purpose now and then. We blink less when staring at screens, which can dry the eyes.',
    'Breathe in for 4 counts and out for 6. A few slow breaths like this can help you feel calmer.',
    'Take phone calls standing up or walking around when you can.',
    'A short walk after a meal helps your body handle the sugar from it.',
    'Open and close your hands, then gently stretch your fingers and wrists back.',
    'Getting daylight during the day helps you sleep better at night.',
    'Keep your wrists straight and relaxed while you type.',
    'Your chair should support the natural curve of your lower back. A small cushion can help.',
    'Climbing a flight of stairs is a quick way to get your heart going.',
    'Long sitting tightens the front of your hips. A gentle lunge stretch helps undo it.',
    'Calf raises help pump blood from your legs back up to your heart.',
    'Try a walking meeting for short catch-ups.',
    'Put your water bottle a few steps away, so you have to get up to refill it.',
    'Most adults need 7 to 9 hours of sleep. Tired bodies tend to move less.',
    'Gently pull your chin straight back, making a "double chin". It helps a forward-head posture.',
    'Fruit, nuts or yoghurt keep your energy steadier than sugary snacks.',
    'Adults are advised to get at least 150 minutes of moderate activity a week. Short walks count.',
    'Every bit of movement counts. Even pacing while you think burns more energy than sitting still.',
    'Unclench your jaw and drop your shoulders. Let any tension go.',
    'Tired eyes? Cup your palms over them for 30 seconds and relax.',
    'Open a window for a few minutes. Fresh air helps you stay alert.',
    'Keep things you use often within easy reach, so you do not twist and stretch awkwardly.',
    'A short walk outside can lift your mood and clear your head.',
    'If you have a standing desk, switch between sitting and standing through the day.',
    'Feeling tired? You might be thirsty. Try a glass of water first.',
    'Stand on one leg while you wait for the kettle. It trains your balance.',
    'Swap one lift ride today for the stairs.',
    'For everyday back stiffness, gentle movement usually helps more than staying still.',
    'Keep your mouse close to the keyboard so your arm can stay relaxed.',
    'Squeeze your shoulder blades together for 5 seconds, then relax. Repeat 5 times.',
    'Circle your ankles while you sit. It helps keep blood moving in your legs.',
    'Check in with yourself: are you hungry, thirsty, or just tired?',
    'Sit all the way back in your chair instead of perching on the edge.',
    'Stretch tall: interlace your fingers and push your palms up towards the ceiling.'
)
$script:TipBag = [System.Collections.Generic.List[string]]::new()
# Gives the next tip, going through all of them in a random order before any repeats.
function Get-NextTip {
    if ($script:TipBag.Count -eq 0) { foreach ($t in ($script:Tips | Get-Random -Count $script:Tips.Count)) { $script:TipBag.Add($t) } }
    $t = $script:TipBag[0]; $script:TipBag.RemoveAt(0); $t
}
