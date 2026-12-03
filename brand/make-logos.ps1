# Tinop - make-logos.ps1
# Builds the extra logo files in brand\logo from one set of shapes, so every version matches:
#   flat and one-colour marks, the gold shapes on their own (one colour only), the small-size mark,
#   and the name lockups (the word "Tinop" turned into outlines, so no font is needed to show them).
# Each SVG is drawn to PNG by Microsoft Edge (installed with Windows), so the pictures are exactly the SVGs.
# Run it again after changing the shapes or colours:  powershell -ExecutionPolicy Bypass -File "brand\make-logos.ps1"
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase, System.Drawing
$brand = $PSScriptRoot
$out = Join-Path $brand 'logo'
$fonts = Join-Path (Split-Path $brand -Parent) 'fonts'
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'Microsoft Edge is needed to draw the PNGs.' }

# ---- colours (brand\tokens.json)
$navy = '#0B1660'; $plum = '#120D24'; $sun = '#F8DC3A'; $amber = '#E8821E'
$goldFlat = '#F0AF2C'          # gold-flat: the one gold for flat and one-colour uses (between gold-sun and gold-amber)
$inkDark = '#ECEEF2'; $inkLight = '#16181F'

# ---- the shapes, on the 64 x 64 tile (the same geometry as tinop-mark.svg and the app's own drawing)
# $fill: a colour, or 'url(#id)' for a gradient. Drawn 1.12x around the centre, as on the tile.
function Get-Shapes([string]$fill) {
@"
  <g transform="translate(32 32) scale(1.12) translate(-32 -32)">
    <polyline points="13.9,29.9 32,15.1 50.1,29.9" fill="none" stroke="$fill" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
    <path d="M30.734,22.594 L32,20.36 L33.266,22.594 A2,2 0 0 0 30.734,22.594 Z" fill="$fill"/>
    <circle cx="32" cy="30.6" r="4.4" fill="$fill"/>
    <line x1="32" y1="44.4" x2="32" y2="48.9" stroke="$fill" stroke-width="13.4" stroke-linecap="round"/>
  </g>
"@
}
# The same shapes reworked for 16 to 32 pixels: on whole pixels at 16 px, wider gaps so the dot stays apart, no glow.
function Get-SmallShapes([string]$fill) {
@"
  <polyline points="12,30 32,14 52,30" fill="none" stroke="$fill" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="32" cy="32" r="4.5" fill="$fill"/>
  <line x1="32" y1="47" x2="32" y2="52" stroke="$fill" stroke-width="12" stroke-linecap="round"/>
"@
}
$gradTile = "<linearGradient id=""tile"" x1=""1"" y1=""0"" x2=""0"" y2=""1""><stop offset=""0"" stop-color=""$navy""/><stop offset=""1"" stop-color=""$plum""/></linearGradient>"
function Get-GoldGrad([string]$id, [double]$y1, [double]$y2) { "<linearGradient id=""$id"" gradientUnits=""userSpaceOnUse"" x1=""0"" y1=""$y1"" x2=""0"" y2=""$y2""><stop offset=""0"" stop-color=""$sun""/><stop offset=""1"" stop-color=""$amber""/></linearGradient>" }
# The full-colour mark (as tinop-mark.svg), as a group that can sit inside a larger picture.
function Get-FullMark {
@"
  <rect width="64" height="64" rx="16" fill="url(#tile)"/>
  <ellipse cx="32" cy="32" rx="22" ry="22" fill="url(#glowA)"/>
  <ellipse cx="32" cy="58" rx="16" ry="4.5" fill="url(#glowB)"/>
  <g transform="translate(32 32) scale(1.12) translate(-32 -32)">
    <polyline points="13.9,29.9 32,15.1 50.1,29.9" fill="none" stroke="url(#head)" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
    <path d="M30.734,22.594 L32,20.36 L33.266,22.594 A2,2 0 0 0 30.734,22.594 Z" fill="url(#head)"/>
    <line x1="32" y1="44.4" x2="32" y2="48.9" stroke="url(#stem)" stroke-width="13.4" stroke-linecap="round"/>
    <circle cx="32" cy="30.6" r="4.4" fill="url(#dot)"/>
  </g>
"@
}
$fullDefs = @"
    $gradTile
    <radialGradient id="glowA"><stop offset="0" stop-color="$amber" stop-opacity="0.18"/><stop offset="1" stop-color="$amber" stop-opacity="0"/></radialGradient>
    <radialGradient id="glowB"><stop offset="0" stop-color="$amber" stop-opacity="0.63"/><stop offset="1" stop-color="$amber" stop-opacity="0"/></radialGradient>
    $(Get-GoldGrad 'head' 8.6 34.9)
    $(Get-GoldGrad 'stem' 37.7 55.6)
    <linearGradient id="dot" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="$sun"/><stop offset="1" stop-color="$amber"/></linearGradient>
"@

function New-Svg([string]$viewBox, [string]$label, [string]$defs, [string]$body, [string]$note) {
    $d = $(if ($defs) { "  <defs>`n$defs`n  </defs>`n" } else { '' })
@"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="$viewBox" role="img" aria-label="$label">
  <!-- $note -->
$d$body
</svg>
"@
}
function Save-Svg([string]$name, [string]$svg) {
    [IO.File]::WriteAllText((Join-Path $out $name), $svg.Replace("`r`n", "`n"), [Text.UTF8Encoding]::new($false))
}
# Draws an SVG to a PNG of w x h pixels (transparent where the SVG is), with Edge.
function Save-Png([string]$svgName, [string]$pngName, [int]$w, [int]$h) {
    $svg = [IO.File]::ReadAllText((Join-Path $out $svgName))
    $html = "<!doctype html><html><head><meta charset=""utf-8""><style>html,body{margin:0;background:transparent;overflow:hidden}svg{display:block;width:${w}px;height:${h}px}</style></head><body>$svg</body></html>"
    $tmp = Join-Path $env:TEMP ('tinop-logo-' + [guid]::NewGuid().ToString('N') + '.html')
    [IO.File]::WriteAllText($tmp, $html, [Text.UTF8Encoding]::new($false))
    $png = Join-Path $out $pngName
    if (Test-Path $png) { Remove-Item $png }
    $ErrorActionPreference = 'Continue'   # (Edge reports progress on its error stream)
    & $edge --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --default-background-color=00000000 "--window-size=$w,$h" "--screenshot=$png" ('file:///' + $tmp.Replace('\', '/')) 2>&1 | Out-Null
    for ($i = 0; $i -lt 50 -and -not (Test-Path $png); $i++) { Start-Sleep -Milliseconds 100 }
    Remove-Item $tmp -ErrorAction SilentlyContinue
    if (-not (Test-Path $png)) { throw "Edge did not draw $pngName" }
}

# ---- 1. flat: the same mark with no gradients or glow (for print, embroidery, anywhere effects don't reproduce)
Save-Svg 'tinop-mark-flat.svg' (New-Svg '0 0 64 64' 'Tinop' '' ("  <rect width=""64"" height=""64"" rx=""16"" fill=""$navy""/>`n" + (Get-Shapes $goldFlat)) 'Tinop mark, flat: one navy, one gold. For print and anywhere gradients do not reproduce.')
# ---- 2. one colour: the tile in a single colour with the shapes cut out of it (stamps, single-ink print, watermarks)
foreach ($v in @(@('navy', $navy), @('black', '#000000'), @('white', '#FFFFFF'))) {
    $defs = "    <mask id=""cut""><rect width=""64"" height=""64"" fill=""#fff""/>`n$(Get-Shapes '#000')    </mask>"
    Save-Svg "tinop-mark-onecolour-$($v[0]).svg" (New-Svg '0 0 64 64' 'Tinop' $defs "  <rect width=""64"" height=""64"" rx=""16"" fill=""$($v[1])"" mask=""url(#cut)""/>" "Tinop mark in one colour ($($v[0])): the tile with the shapes cut out, so the background shows through.")
}
# ---- 3. the shapes alone, one colour only (embroidery, engraving, a small mark on merchandise). Never in the gradient.
foreach ($v in @(@('gold', $goldFlat), @('navy', $navy), @('black', '#000000'), @('white', '#FFFFFF'))) {
    Save-Svg "tinop-glyph-$($v[0]).svg" (New-Svg '4.5 5 55 55' 'Tinop' '' (Get-Shapes $v[1]) "The Tinop shapes without their tile, in one colour ($($v[0])). Only for single-colour uses; the full-colour mark always sits on its tile.")
}
# ---- 4. small sizes (16 to 32 px)
Save-Svg 'tinop-mark-small.svg' (New-Svg '0 0 64 64' 'Tinop' ("    $gradTile`n    " + (Get-GoldGrad 'gold' 9 58)) ("  <rect width=""64"" height=""64"" rx=""15"" fill=""url(#tile)""/>`n" + (Get-SmallShapes 'url(#gold)')) 'Tinop mark for 16 to 32 pixels: on whole pixels at 16 px, wider gaps, no glow. Above 32 px use tinop-mark.svg.')

# ---- 5. the name, as outlines (Poppins SemiBold), for the lockups
$fontDir = [Uri]::new(($fonts.TrimEnd('\') + '\'))
$family = [System.Windows.Media.FontFamily]::new($fontDir, './#Poppins')
$face = [System.Windows.Media.Typeface]::new($family, [System.Windows.FontStyles]::Normal, [System.Windows.FontWeights]::SemiBold, [System.Windows.FontStretches]::Normal)
$gt = $null
if (-not $face.TryGetGlyphTypeface([ref]$gt) -or $gt.FontUri.LocalPath -notlike '*Poppins-SemiBold*') { throw "Poppins SemiBold not found in $fonts" }
function Get-Text([string]$s) {
    [System.Windows.Media.FormattedText]::new($s, [Globalization.CultureInfo]::InvariantCulture, [System.Windows.FlowDirection]::LeftToRight, $face, 100, [System.Windows.Media.Brushes]::Black)
}
$word = Get-Text 'Tinop'
$geo = $word.BuildGeometry([System.Windows.Point]::new(0, 0))
$path = [System.Windows.Media.PathGeometry]::CreateFromGeometry($geo).ToString([Globalization.CultureInfo]::InvariantCulture) -replace '^F[01]', ''
$wb = $geo.Bounds
$capTop = (Get-Text 'T').BuildGeometry([System.Windows.Point]::new(0, 0)).Bounds.Top   # top of the capital T
$baseline = $word.Baseline
$capH = $baseline - $capTop
# rules from the brand book: cap height half the tile, gap a quarter of the tile
$k = 32 / $capH
$textW = $wb.Width * $k
$stackH = 80 + 32 + [Math]::Max(0, $wb.Bottom - $baseline) * $k + 1   # room for the tail of the p
function Get-Word([double]$x, [double]$capTopY, [string]$fill) {
    $tx = $x - $wb.Left * $k; $ty = $capTopY - $capTop * $k
    '  <path transform="translate({0:0.###} {1:0.###}) scale({2:0.#####})" fill="{3}" d="{4}"/>' -f $tx, $ty, $k, $fill, $path
}
$fmt = [Globalization.CultureInfo]::InvariantCulture
foreach ($bg in @(@('on-dark', $inkDark), @('on-light', $inkLight))) {
    # horizontal: tile, a quarter-tile gap, the name with its capitals half the tile high, centred on the tile
    $w = 64 + 16 + $textW
    $body = (Get-FullMark) + "`n" + (Get-Word 80 16 $bg[1])
    Save-Svg "tinop-lockup-horizontal-$($bg[0]).svg" (New-Svg ([string]::Format($fmt, '0 0 {0:0.###} 64', $w)) 'Tinop' $fullDefs $body "Tinop lockup, horizontal, for $($bg[0].Replace('on-', '')) backgrounds. The name is outlined Poppins SemiBold. Keep a quarter of the tile clear around it.")
    # stacked: the tile centred above the name
    $sw = [Math]::Max(64, $textW); $tileX = ($sw - 64) / 2
    $body = "  <g transform=""translate($([string]::Format($fmt, '{0:0.###}', $tileX)) 0)"">`n" + (Get-FullMark) + "  </g>`n" + (Get-Word (($sw - $textW) / 2) 80 $bg[1])
    Save-Svg "tinop-lockup-stacked-$($bg[0]).svg" (New-Svg ([string]::Format($fmt, '0 0 {0:0.###} {1:0.###}', $sw, $stackH)) 'Tinop' $fullDefs $body "Tinop lockup, stacked, for $($bg[0].Replace('on-', '')) backgrounds. The name is outlined Poppins SemiBold.")
}

# ---- 6. pictures
foreach ($n in 'tinop-mark-flat', 'tinop-mark-onecolour-navy', 'tinop-mark-onecolour-black', 'tinop-mark-onecolour-white',
               'tinop-glyph-gold', 'tinop-glyph-navy', 'tinop-glyph-black', 'tinop-glyph-white') { Save-Png "$n.svg" "$n-512.png" 512 512 }
foreach ($s in 16, 24, 32) { Save-Png 'tinop-mark-small.svg' "tinop-mark-$s.png" $s $s }
$hw = [int][Math]::Round(256 * (64 + 16 + $textW) / 64)
$sw = [int][Math]::Round(256 * [Math]::Max(64, $textW) / $stackH)
foreach ($bg in 'on-dark', 'on-light') {
    Save-Png "tinop-lockup-horizontal-$bg.svg" "tinop-lockup-horizontal-$bg.png" $hw 256
    Save-Png "tinop-lockup-stacked-$bg.svg" "tinop-lockup-stacked-$bg.png" $sw 256
}
"Logo files written to $out"
