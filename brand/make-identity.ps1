# Tinop - make-identity.ps1
# Builds the rest of the brand identity from the logo files (make-logos.ps1) and the pages in brand\templates:
#   illustration\  the moving figure from the break screen, in still poses
#   pattern\       rising chevrons, from the head of the mark
#   web\           favicons, home-screen icons and the web manifest
#   social\        profile pictures, banners, posts and stories
#   store\         Microsoft Store listing art
#   print\         business card, letterhead and stickers (PDF), with previews
#   email\         the email signature, with a preview
#   tinop-brand-guidelines.pdf   everything in one document
# The pages in brand\templates are the editable sources: change the words there, then run this again.
# Microsoft Edge (installed with Windows) draws every page, so the pictures and PDFs match the pages exactly.
#   powershell -ExecutionPolicy Bypass -File "brand\make-identity.ps1"
$ErrorActionPreference = 'Stop'
$brand = $PSScriptRoot
$tpl = Join-Path $brand 'templates'
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'Microsoft Edge is needed to draw the pictures.' }
if (-not (Test-Path (Join-Path $brand 'logo\tinop-lockup-horizontal-on-dark.svg'))) { throw 'Run make-logos.ps1 first.' }
$fmt = [Globalization.CultureInfo]::InvariantCulture

# ---- colours (brand\tokens.json)
$inkDark = '#ECEEF2'; $inkLight = '#16181F'; $goldFlat = '#F0AF2C'; $amber = '#E8821E'; $navy = '#0B1660'; $plum = '#120D24'

function Save-Text([string]$path, [string]$text) {
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), [Text.UTF8Encoding]::new($false))
}
function Copy-To([string]$from, [string]$to) {
    $dir = Split-Path $to -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    Copy-Item $from $to -Force
}
function Get-Url([string]$page, [string]$hash) {
    'file:///' + (Join-Path $tpl $page).Replace('\', '/').Replace(' ', '%20') + $(if ($hash) { "#$hash" } else { '' })
}
function Invoke-Edge([string[]]$a, [string]$outFile) {
    if (Test-Path $outFile) { Remove-Item $outFile }
    $dir = Split-Path $outFile -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $ErrorActionPreference = 'Continue'   # (Edge reports progress on its error stream)
    & $edge --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files --virtual-time-budget=4000 @a 2>&1 | Out-Null
    for ($i = 0; $i -lt 80 -and -not (Test-Path $outFile); $i++) { Start-Sleep -Milliseconds 100 }
    if (-not (Test-Path $outFile)) { throw "Edge did not make $outFile" }
}
# A page drawn to a w x h picture. scale: device pixels per CSS pixel (for print previews).
function Save-Shot([string]$page, [string]$hash, [string]$png, [int]$w, [int]$h, [double]$scale = 1, [switch]$Opaque) {
    $bg = $(if ($Opaque) { 'FFFFFFFF' } else { '00000000' })
    Invoke-Edge @("--force-device-scale-factor=$($scale.ToString($fmt))", "--default-background-color=$bg", "--window-size=$w,$h", "--screenshot=$png", (Get-Url $page $hash)) $png
    "  $([IO.Path]::GetFileName($png))"
}
function Save-Pdf([string]$page, [string]$pdf) {
    Invoke-Edge @('--no-pdf-header-footer', '--print-to-pdf-no-header', "--print-to-pdf=$pdf", (Get-Url $page '')) $pdf
    "  $([IO.Path]::GetFileName($pdf))"
}

# ---- 1. illustration: the figure from the break screen (lib\BreakScreen.ps1, BreakFx.Figure), in still poses.
# Same bones and joints: hips at (60, 94) on a 120 x 160 canvas, legs 28 + 28, spine 36, arms 24 + 22, head 22 across,
# strokes 7 wide with round ends. Angles in degrees, clockwise, as in the app:
#   lean, body up/down, head tilt, left arm (shoulder, elbow), right arm, left leg (hip, knee), right leg.
$poses = [ordered]@{
    stand   = @(0, -1.5, 0, 16, 0, -16, 0, 9, 0, -9, 0)
    reach   = @(0, -5, 0, 152, 5, -152, -5, 7, 0, -7, 0)
    march   = @(0, -2, 0, 40, 60, -20, 0, 32, -60, -9, 0)
    squat   = @(0, 13, 0, 85, 0, -85, 0, 50, -80, -50, 80)
    balance = @(0, 0, 0, 80, 0, -80, 0, 4, 0, -40, 80)
    look    = @(0, 0, -5, 20, 0, -140, -128, 9, 0, -9, 0)
    open    = @(0, -1, 0, 42, -62, -42, 62, 9, 0, -9, 0)
    lunge   = @(0, 5.5, 0, 24, 0, -24, 0, 35, -45, -35, 45)
}
function F([double]$v) { $v.ToString('0.###', $fmt) }
function Get-Limb([double]$x, [double]$y, [double]$a1, [double]$l1, [double]$a2, [double]$l2, [string]$extra = '') {
    "<g transform=""translate($(F $x) $(F $y)) rotate($(F $a1))""><line y2=""$(F $l1)""/><g transform=""translate(0 $(F $l1)) rotate($(F $a2))""><line y2=""$(F $l2)""/>$extra</g></g>"
}
function Get-Figure([double[]]$p, [string]$body, [string]$head, [string]$id) {
    $legs = (Get-Limb -4 0 $p[7] 28 $p[8] 28) + (Get-Limb 4 0 $p[9] 28 $p[10] 28)
    $arms = (Get-Limb 0 -34 $p[3] 24 $p[4] 22) + (Get-Limb 0 -34 $p[5] 24 $p[6] 22)
    $torso = "<g transform=""rotate($(F $p[0]))""><line y2=""-36""/><g transform=""translate(0 -38) rotate($(F $p[2]))""><circle cy=""-14"" r=""11"" fill=""$head"" stroke=""none""/></g>$arms</g>"
@"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 160" role="img" aria-label="Tinop figure: $id">
  <!-- The Tinop figure ($id), as drawn on the break screen. Made by brand\make-identity.ps1. -->
  <defs><radialGradient id="ground"><stop offset="0" stop-color="$head" stop-opacity="0.35"/><stop offset="1" stop-color="$head" stop-opacity="0"/></radialGradient></defs>
  <ellipse cx="60" cy="152" rx="35" ry="5" fill="url(#ground)"/>
  <g transform="translate(60 $(F (94 + $p[1])))" stroke="$body" stroke-width="7" stroke-linecap="round" fill="none">$legs$torso</g>
</svg>
"@
}
"Illustration"
foreach ($name in $poses.Keys) {
    Save-Text (Join-Path $brand "illustration\tinop-figure-$name-on-dark.svg") (Get-Figure $poses[$name] $inkDark $goldFlat $name)
    Save-Text (Join-Path $brand "illustration\tinop-figure-$name-on-light.svg") (Get-Figure $poses[$name] $inkLight $amber $name)
    "  tinop-figure-$name"
}

# ---- 2. pattern: the mark's head (the chevron) repeated, rising. A seamless 64 x 64 tile, two chevrons per tile.
# The chevron is the mark's own (13.9,29.9 - 32,15.1 - 50.1,29.9) at half size.
function Get-Tile([string]$col, [double]$op) {
@"
<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
  <!-- Tinop pattern tile: rising chevrons from the head of the mark. Repeat it; scale it as a whole. Made by brand\make-identity.ps1. -->
  <g fill="none" stroke="$col" stroke-opacity="$(F $op)" stroke-width="5" stroke-linecap="round" stroke-linejoin="round">
    <polyline points="6.95,19.7 16,12.3 25.05,19.7"/>
    <polyline points="38.95,51.7 48,44.3 57.05,51.7"/>
  </g>
</svg>
"@
}
"Pattern"
Save-Text (Join-Path $brand 'pattern\tinop-pattern-tile-gold.svg') (Get-Tile $goldFlat 0.16)
Save-Text (Join-Path $brand 'pattern\tinop-pattern-tile-navy.svg') (Get-Tile $navy 0.08)
Save-Text (Join-Path $brand 'pattern\tinop-pattern-tile-white.svg') (Get-Tile '#FFFFFF' 0.10)
Save-Shot 'pattern.html' 'dark' (Join-Path $brand 'pattern\tinop-pattern-dark.png') 1600 900
Save-Shot 'pattern.html' 'light' (Join-Path $brand 'pattern\tinop-pattern-light.png') 1600 900

# ---- 3. web: favicons and home-screen icons
"Web"
$web = Join-Path $brand 'web'
Copy-To (Join-Path $brand 'logo\tinop-mark-small.svg') (Join-Path $web 'favicon.svg')
Save-Shot 'icon.html' 'full&s=180' (Join-Path $web 'apple-touch-icon.png') 180 180
Save-Shot 'icon.html' 'tile&s=192' (Join-Path $web 'icon-192.png') 192 192
Save-Shot 'icon.html' 'tile&s=512' (Join-Path $web 'icon-512.png') 512 512
Save-Shot 'icon.html' 'mask&s=512' (Join-Path $web 'icon-maskable-512.png') 512 512
# favicon.ico: 16, 32 and 48 pixels, each stored as a PNG inside the icon file
$icoPngs = @(@(16, (Join-Path $brand 'logo\tinop-mark-16.png')), @(32, (Join-Path $brand 'logo\tinop-mark-32.png')), @(48, (Join-Path $brand 'logo\tinop-mark-48.png')))
$ms = [IO.MemoryStream]::new(); $bw = [IO.BinaryWriter]::new($ms)
$bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$icoPngs.Count)
$datas = @($icoPngs | ForEach-Object { , [IO.File]::ReadAllBytes($_[1]) })
$offset = 6 + 16 * $icoPngs.Count
for ($i = 0; $i -lt $icoPngs.Count; $i++) {
    $s = $icoPngs[$i][0]
    $bw.Write([byte]$s); $bw.Write([byte]$s); $bw.Write([byte]0); $bw.Write([byte]0)
    $bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$datas[$i].Length); $bw.Write([uint32]$offset)
    $offset += $datas[$i].Length
}
foreach ($d in $datas) { $bw.Write($d) }
$bw.Flush(); [IO.File]::WriteAllBytes((Join-Path $web 'favicon.ico'), $ms.ToArray()); $bw.Dispose()
"  favicon.ico"
Save-Text (Join-Path $web 'site.webmanifest') @"
{
  "name": "Tinop",
  "short_name": "Tinop",
  "description": "Reminds you to stand up and move.",
  "icons": [
    { "src": "icon-192.png", "sizes": "192x192", "type": "image/png" },
    { "src": "icon-512.png", "sizes": "512x512", "type": "image/png" },
    { "src": "icon-maskable-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable" }
  ],
  "theme_color": "#0b1660",
  "background_color": "#12141a",
  "display": "standalone"
}
"@
Save-Text (Join-Path $web 'head.html') @"
<!-- Tinop: paste into the <head> of every page, with the files in this folder at the site's root. -->
<link rel="icon" href="/favicon.ico" sizes="48x48">
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="manifest" href="/site.webmanifest">
<meta name="theme-color" content="#0b1660">
<meta property="og:image" content="/tinop-social-preview.png">
"@

# ---- 4. social
"Social"
$soc = Join-Path $brand 'social'
Save-Shot 'avatar.html' 'dark' (Join-Path $soc 'tinop-avatar-dark.png') 800 800
Save-Shot 'avatar.html' 'light' (Join-Path $soc 'tinop-avatar-light.png') 800 800
Save-Shot 'banner.html' 'sw=1500&sh=380' (Join-Path $soc 'tinop-banner-x-1500x500.png') 1500 500
Save-Shot 'banner.html' 'sw=1584&sh=300' (Join-Path $soc 'tinop-banner-linkedin-1584x396.png') 1584 396
Save-Shot 'banner.html' 'sw=1546&sh=423' (Join-Path $soc 'tinop-banner-youtube-2560x1440.png') 2560 1440
Save-Shot 'banner.html' 'sw=1280&sh=640&preview=1' (Join-Path $soc 'tinop-social-preview.png') 1280 640
Save-Shot 'post.html' 'tip' (Join-Path $soc 'tinop-post-tip-1080.png') 1080 1080
Save-Shot 'post.html' 'move' (Join-Path $soc 'tinop-post-move-1080.png') 1080 1080
Save-Shot 'post.html' 'tip&story=1' (Join-Path $soc 'tinop-story-tip-1080x1920.png') 1080 1920
Save-Shot 'post.html' 'move&story=1' (Join-Path $soc 'tinop-story-move-1080x1920.png') 1080 1920

# ---- 5. Microsoft Store listing art (check the sizes Partner Center asks for when you submit)
"Store"
$st = Join-Path $brand 'store'
Save-Shot 'store.html' 'box' (Join-Path $st 'tinop-store-box-art-2160.png') 2160 2160
Save-Shot 'store.html' 'poster' (Join-Path $st 'tinop-store-poster-art-1440x2160.png') 1440 2160
Save-Shot 'store.html' 'hero' (Join-Path $st 'tinop-store-hero-art-3840x2160.png') 3840 2160
Save-Shot 'icon.html' 'tile&s=300' (Join-Path $st 'tinop-store-logo-300.png') 300 300

# ---- 6. print: PDFs for the printer, and pictures to preview them
"Print"
$pr = Join-Path $brand 'print'
Save-Pdf 'business-card.html' (Join-Path $pr 'tinop-business-card.pdf')
Save-Pdf 'letterhead.html' (Join-Path $pr 'tinop-letterhead-a4.pdf')
Save-Pdf 'stickers.html' (Join-Path $pr 'tinop-stickers-a4.pdf')
# previews at 300 dpi (CSS pixels are 96 per inch); the card without its 3 mm bleed
Save-Shot 'business-card.html' 'front&trim=1' (Join-Path $pr 'tinop-business-card-front.png') 321 208 3.125 -Opaque
Save-Shot 'business-card.html' 'back&trim=1' (Join-Path $pr 'tinop-business-card-back.png') 321 208 3.125 -Opaque
Save-Shot 'letterhead.html' '' (Join-Path $pr 'tinop-letterhead-a4.png') 794 1123 1.5 -Opaque

# ---- 7. email signature
"Email"
Copy-To (Join-Path $tpl 'email-signature.html') (Join-Path $brand 'email\tinop-email-signature.html')
Save-Shot 'email-signature.html' 'preview' (Join-Path $brand 'email\tinop-email-signature.png') 600 200 2 -Opaque

# ---- 8. the guidelines, last (they show the files made above)
"Guidelines"
Save-Pdf 'guidelines.html' (Join-Path $brand 'tinop-brand-guidelines.pdf')
"Done."
