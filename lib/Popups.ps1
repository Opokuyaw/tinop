# Tinop - Popups.ps1
# The small note in the corner, the "Your week" flyout, and the heads-up before a break.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- toast (small note in the corner)
# Notes, the heads-up and Your week show on the screen you're using (the one with the mouse pointer).
function Get-NoteArea {
    if ($script:Headless) { return [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea }
    [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position).WorkingArea
}
# Long enough to read: at least the time asked for, and about a third of a second a word on top of a few seconds.
function Get-ToastSeconds([string]$title, [string]$text, [int]$seconds) {
    $words = @(("$title $text").Split(' ', [StringSplitOptions]::RemoveEmptyEntries)).Count
    [int][Math]::Max($seconds, [Math]::Ceiling(4 + $words * 0.3))
}
# Tells a screen reader (Narrator, NVDA) about something that appeared without taking the focus.
function Send-ScreenReaderNote($ctl, [string]$text) {
    try { [void]$ctl.AccessibilityObject.RaiseAutomationNotification([System.Windows.Forms.Automation.AutomationNotificationKind]::Other, [System.Windows.Forms.Automation.AutomationNotificationProcessing]::ImportantMostRecent, $text) } catch {}
}
# -ByItself: nothing you did asked for this note, so it stays away during Do not disturb.
function Show-Toast([string]$title, [string]$text, [int]$seconds = 7, [switch]$ByItself) {
    if ($ByItself -and (Test-QuietNow)) { return }
    $seconds = Get-ToastSeconds $title $text $seconds
    if ($script:Headless) { $script:LastToast = $title; $script:LastToastText = $text; $script:LastToastSeconds = $seconds; return }
    try {
        if ($script:ToastForm) { $script:ToastForm.Close(); $script:ToastForm.Dispose(); $script:ToastForm = $null }
        $f = [QuietForm]::new()
        $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.ShowInTaskbar = $false; $f.TopMost = $true
        $f.BackColor = $C_Panel; $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
        $f.Padding = [System.Windows.Forms.Padding]::new((Px 16))
        $t = [System.Windows.Forms.TableLayoutPanel]::new()
        $t.AutoSize = $true; $t.AutoSizeMode = 'GrowAndShrink'; $t.ColumnCount = 2; $t.Dock = 'Fill'; $t.BackColor = $C_Panel
        $logo = [LogoControl]::new(); $logo.Size = [System.Drawing.Size]::new((Px 40), (Px 40))
        $logo.C1 = $LogoGreen[0]; $logo.C2 = $LogoGreen[1]; $logo.Margin = [System.Windows.Forms.Padding]::new(0, (Px 2), (Px 12), 0)
        $tt = New-Label $title (Fnt 12 'Bold') $C_Text (Px 300); $tt.Anchor = 'Left'; $tt.TextAlign = 'MiddleLeft'
        $tx = New-Label $text (Fnt 10) $C_Muted (Px 300); $tx.Anchor = 'Left'; $tx.TextAlign = 'MiddleLeft'
        $t.Controls.Add($logo, 0, 0); $t.SetRowSpan($logo, 2)
        $t.Controls.Add($tt, 1, 0); $t.Controls.Add($tx, 1, 1)
        $f.Controls.Add($t)
        foreach ($ctl in @($f, $t, $tt, $tx, $logo)) { $ctl.add_Click({ $script:ToastHideAt = [DateTime]::UtcNow }) }   # click to dismiss; it stays while the pointer is on it
        $f.AccessibleName = $title; $f.AccessibleDescription = $text
        $null = $f.Handle
        [SubNative]::RoundCorners($f.Handle)
        $f.PerformLayout()
        $wa = Get-NoteArea
        $bottom = $wa.Bottom - (Px 16)
        if ($script:WarnForm -and $script:WarnForm.Visible) {
            $mine = [System.Drawing.Rectangle]::new($wa.Right - $f.Width - (Px 16), $bottom - $f.Height, $f.Width, $f.Height)
            $hu = [System.Drawing.Rectangle]::new($script:WarnForm.Left, $script:WarnFinalY, $script:WarnForm.Width, $script:WarnForm.Height)
            if ($mine.IntersectsWith($hu)) { $bottom = $script:WarnFinalY - (Px 10) }
        }
        $script:ToastFinalY = $bottom - $f.Height
        $f.Location = [System.Drawing.Point]::new($wa.Right - $f.Width - (Px 16), $script:ToastFinalY + (Get-SlidePx))
        $f.Show()
        $script:ToastForm = $f; $script:ToastLogo = $logo
        $script:ToastShownAt = [DateTime]::UtcNow
        $script:ToastHideAt = [DateTime]::UtcNow.AddSeconds($seconds)
        Send-ScreenReaderNote $f "$title. $text"
        Start-Anim
    } catch { Write-Log "toast: $_"; Show-Balloon $title $text }
}

# ---------------------------------------------------------------- "Your week": a flyout above the tray icon
# Three headline numbers, then breaks done per day for the last 7 days (hover a day for its details).
$script:WeekBar = Rgb 196 132 14       # deep amber from the logo; checked for contrast on the dark panel
$script:WeekForm = $null
$script:WeekClosedAt = [DateTime]::MinValue
function Format-Minutes([double]$m) {
    $m = [int][Math]::Round($m)
    if ($m -lt 60) { return "$m" }
    '{0}h {1:00}' -f [int][Math]::Floor($m / 60), ($m % 60)
}
function Format-WeekCompare([int]$now, [int]$before) {
    if ($before -eq 0 -and $now -eq 0) { return 'nothing yet this week' }
    if ($before -eq 0) { return 'up from 0 the week before' }
    $d = $now - $before
    if ($d -gt 0) { return "$d more than the week before" }
    if ($d -lt 0) { return "$(-$d) fewer than the week before" }
    'same as the week before'
}
function Show-Week([switch]$NoShow) {
    if ($script:WeekForm -and -not $script:WeekForm.IsDisposed) { $script:WeekForm.Close(); return }   # a second click closes it
    if (([DateTime]::UtcNow - $script:WeekClosedAt).TotalMilliseconds -lt 400) { return }             # ...even when clicking closed it first
    $w = Get-WeekSummary
    $script:WeekData = $w
    $f = [System.Windows.Forms.Form]::new()       # a normal window (not a QuietForm), so it takes focus and can close when you click away
    $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.ShowInTaskbar = $false; $f.TopMost = $true; $f.KeyPreview = $true
    $f.BackColor = $C_Panel; $f.ForeColor = $C_Text; $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
    $f.Padding = [System.Windows.Forms.Padding]::new((Px 20), (Px 16), (Px 20), (Px 16))
    $t = [System.Windows.Forms.TableLayoutPanel]::new()
    $t.AutoSize = $true; $t.AutoSizeMode = 'GrowAndShrink'; $t.ColumnCount = 1; $t.BackColor = $C_Panel; $t.Dock = 'Fill'
    $width = Px 380

    # header: title on the left, a close button on the right (also what Escape presses)
    $hd = [System.Windows.Forms.TableLayoutPanel]::new(); $hd.ColumnCount = 2; $hd.AutoSize = $true; $hd.BackColor = $C_Panel
    $hd.Width = $width; $hd.MinimumSize = [System.Drawing.Size]::new($width, 0); $hd.Margin = [System.Windows.Forms.Padding]::new(0)   # full width, so the close button sits at the right
    [void]$hd.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Percent', 100)); [void]$hd.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize'))
    $title = New-Label 'Your week' (Fnt 15 'Bold') $C_Text; $title.Anchor = 'Left'; $title.TextAlign = 'MiddleLeft'
    $x = New-FlatButton ([string][char]0x2715) $C_Panel $C_Text 12   # ✕, big enough to hit
    $x.Padding = [System.Windows.Forms.Padding]::new((Px 10), (Px 4), (Px 10), (Px 4)); $x.Margin = [System.Windows.Forms.Padding]::new(0); $x.Anchor = 'Right'
    $x.AccessibleName = 'Close'
    $x.add_Click({ param($s, $e) $s.FindForm().Close() })
    $hd.Controls.Add($title, 0, 0); $hd.Controls.Add($x, 1, 0)
    $f.CancelButton = $x
    $statusText = Get-StatusText
    $nm = Get-NextMeeting                                              # from your calendar, when it's set up
    if ($nm -and $nm.Start.Date -le (Get-Date).Date.AddDays(1)) { $statusText += "`nNext meeting: " + (Format-Meeting $nm) }
    $status = New-Label $statusText (Fnt 9.5) $C_Muted $width; $status.Anchor = 'Left'; $status.TextAlign = 'MiddleLeft'
    $status.Margin = [System.Windows.Forms.Padding]::new((Px 1), 0, 0, (Px 12))
    $t.Controls.Add($hd); $t.Controls.Add($status)

    # three headline numbers
    $tiles = [System.Windows.Forms.TableLayoutPanel]::new()
    $tiles.AutoSize = $true; $tiles.ColumnCount = 3; $tiles.BackColor = $C_Panel; $tiles.Margin = [System.Windows.Forms.Padding]::new(0)
    $tile = {
        param([string]$big, [string]$caption, [string]$sub)
        $p = [System.Windows.Forms.TableLayoutPanel]::new(); $p.ColumnCount = 1; $p.BackColor = $C_Bg
        $tw = [int](($width - (Px 16)) / 3)
        $p.AutoSize = $true; $p.MinimumSize = [System.Drawing.Size]::new($tw, 0); $p.MaximumSize = [System.Drawing.Size]::new($tw, 0)   # grows to fit its text
        $p.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 8), 0)
        $p.Padding = [System.Windows.Forms.Padding]::new((Px 10), (Px 8), (Px 6), (Px 6))
        $b = New-Label $big (Fnt 20 'Bold') $C_Text; $b.Anchor = 'Left'
        $c = New-Label $caption (Fnt 9 'Bold') $C_Text; $c.Anchor = 'Left'
        $s = New-Label $sub (Fnt 8) $C_Muted ([int](($width - (Px 16)) / 3 - (Px 16))); $s.Anchor = 'Left'; $s.TextAlign = 'TopLeft'
        $p.Controls.Add($b); $p.Controls.Add($c); $p.Controls.Add($s)
        $p
    }
    $movedSub = $(if ($w.MovedPartial) { 'on breaks, counted from today on' } else { 'on breaks this week' })
    $t1 = & $tile "$($w.Done)" 'Breaks done' (Format-WeekCompare $w.Done $w.PrevDone)
    $t2 = & $tile (Format-Minutes $w.Moved) 'Time moving' $movedSub
    $t3 = & $tile "$($w.Streak)" 'Day streak' $(if ($w.Streak -gt 0) { 'days in a row with a break' } else { 'take a break to start one' })
    $t3.Margin = [System.Windows.Forms.Padding]::new(0)
    # all three tiles as tall as the tallest
    $th = 0; foreach ($x in @($t1, $t2, $t3)) { $th = [Math]::Max($th, $x.GetPreferredSize([System.Drawing.Size]::Empty).Height) }
    foreach ($x in @($t1, $t2, $t3)) { $x.MinimumSize = [System.Drawing.Size]::new($x.MinimumSize.Width, $th) }
    $tiles.Controls.Add($t1, 0, 0); $tiles.Controls.Add($t2, 1, 0); $tiles.Controls.Add($t3, 2, 0)
    $t.Controls.Add($tiles)

    # today: a ring for the daily goal, sitting time, and one suggestion
    $td = $w.Today; $goal = [Math]::Max(1, [int]$script:S.DailyGoal)
    $today = [System.Windows.Forms.TableLayoutPanel]::new(); $today.ColumnCount = 2; $today.AutoSize = $true; $today.BackColor = $C_Panel
    $today.Margin = [System.Windows.Forms.Padding]::new(0, (Px 14), 0, 0)
    $ring = [System.Windows.Forms.PictureBox]::new(); $ring.Size = [System.Drawing.Size]::new((Px 64), (Px 64)); $ring.BackColor = $C_Panel
    $ring.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 14), 0); $ring.Tag = @($td.Done, $goal)
    $ring.AccessibleName = 'Daily goal'; $ring.AccessibleDescription = '{0} of {1} breaks today' -f $td.Done, $goal; $ring.AccessibleRole = 'Graphic'
    $ring.add_Paint({ param($s, $e) try { Draw-GoalRing $e.Graphics $s.Width $s.Tag[0] $s.Tag[1] } catch { Write-Log "goal ring: $_" } })
    $lines = [System.Windows.Forms.TableLayoutPanel]::new(); $lines.ColumnCount = 1; $lines.AutoSize = $true; $lines.BackColor = $C_Panel; $lines.Margin = [System.Windows.Forms.Padding]::new(0)
    $tw = $width - (Px 80)
    $l1 = New-Label ('Today: {0} of {1} breaks' -f $td.Done, $goal) (Fnt 10 'Bold') $C_Text $tw
    $sat = 'Sitting {0}' -f (Format-Duration $td.Sat)
    if ($td.Longest -ge 1) { $sat += '  -  longest stretch {0}' -f (Format-Duration $td.Longest) }
    $l2 = New-Label $sat (Fnt 9) $C_Muted $tw
    $extra = @(); if ($td.Water -gt 0) { $extra += '{0} glass{1} of water' -f $td.Water, $(if ($td.Water -eq 1) { '' } else { 'es' }) }
    if ($td.Eye -gt 0) { $extra += '{0} eye break{1}' -f $td.Eye, $(if ($td.Eye -eq 1) { '' } else { 's' }) }
    $l4 = New-Label (Get-Insight $w) (Fnt 9) $C_Text $tw
    $l4.Margin = [System.Windows.Forms.Padding]::new(3, (Px 4), 3, 0)
    $ls = @($l1, $l2); if ($extra) { $ls += New-Label ($extra -join '  -  ') (Fnt 9) $C_Muted $tw }; $ls += $l4
    foreach ($l in $ls) { $l.Anchor = 'Left'; $l.TextAlign = 'TopLeft'; $lines.Controls.Add($l) }
    $today.Controls.Add($ring, 0, 0); $today.Controls.Add($lines, 1, 0)
    $t.Controls.Add($today)

    # breaks done per day
    $head = New-Label 'Breaks done per day' (Fnt 9.5 'Bold') $C_Text; $head.Anchor = 'Left'
    $head.Margin = [System.Windows.Forms.Padding]::new((Px 1), (Px 16), 0, (Px 2))
    $t.Controls.Add($head)
    $chart = [System.Windows.Forms.PictureBox]::new()     # (double-buffered, so hovering doesn't flicker)
    $chart.Size = [System.Drawing.Size]::new($width, (Px 140)); $chart.BackColor = $C_Panel; $chart.Margin = [System.Windows.Forms.Padding]::new(0)
    $chart.add_Paint({ param($s, $e) try { Draw-WeekChart $e.Graphics $s.Width $s.Height } catch { Write-Log "week chart: $_" } })
    # the same numbers as words, for screen readers
    $chart.AccessibleName = 'Breaks done per day'; $chart.AccessibleRole = 'Chart'
    $chart.AccessibleDescription = (@($w.Days | ForEach-Object { '{0} {1}' -f $_.Date.ToString('dddd'), $_.Done }) -join ', ')
    $script:WeekHover = -1
    $chart.add_MouseMove({
        param($s, $e)
        $i = [int][Math]::Floor($e.X / ($s.Width / 7)); if ($i -lt 0 -or $i -gt 6) { return }
        if ($i -ne $script:WeekHover) { Set-WeekDay $i }
    })
    $chart.add_MouseLeave({ param($s, $e) Set-WeekDay -1 })
    $t.Controls.Add($chart)
    # under the chart: the week's other numbers, or the details of the day you point at (or pick with the arrow keys)
    $script:WeekFootText = 'Skipped {0}  -  Snoozed {1}  -  point at a day, or press the arrow keys, for its details' -f $w.Skipped, $w.Snoozed
    $foot = New-Label $script:WeekFootText (Fnt 8.5) $C_Muted $width
    $foot.Anchor = 'Left'; $foot.TextAlign = 'TopLeft'; $foot.Margin = [System.Windows.Forms.Padding]::new((Px 1), (Px 4), 0, 0)
    $foot.MinimumSize = [System.Drawing.Size]::new(0, [System.Windows.Forms.TextRenderer]::MeasureText("A`nA", $foot.Font).Height)   # room for two lines, so the window doesn't jump
    $t.Controls.Add($foot)
    $script:WeekChart = $chart; $script:WeekFoot = $foot
    $f.add_KeyDown({
        param($s, $e)
        $k = [string]$e.KeyCode
        if ($k -in 'Left', 'Right') {
            $i = $script:WeekHover
            if ($i -lt 0) { $i = 6 } elseif ($k -eq 'Left') { $i = [Math]::Max(0, $i - 1) } else { $i = [Math]::Min(6, $i + 1) }
            Set-WeekDay $i; $e.Handled = $true
        }
    })

    $row = [System.Windows.Forms.FlowLayoutPanel]::new(); $row.AutoSize = $true; $row.WrapContents = $false; $row.BackColor = $C_Panel
    $row.Margin = [System.Windows.Forms.Padding]::new(0, (Px 14), 0, 0)
    $now = New-FlatButton 'Stand up now' $script:Accents[0] $C_Bg 10   # dark text on green: 8.3:1 (white was 2.2:1)
    $now.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 8), 0)
    $now.add_Click({ try { $script:WeekForm.Close(); Start-Break; Update-Tray } catch { Write-Log "week-now: $_" } })
    $set = New-FlatButton 'Settings' $C_Track $C_Text 10; $set.Margin = [System.Windows.Forms.Padding]::new(0)
    $set.add_Click({ try { $script:WeekForm.Close(); Show-Settings } catch { Write-Log "week-settings: $_" } })
    $row.Controls.Add($now); $row.Controls.Add($set)
    $t.Controls.Add($row)
    $f.Controls.Add($t)

    $f.add_Deactivate({ param($s, $e) $s.Close() })        # click anywhere else and it goes away
    $f.add_FormClosed({ $script:WeekClosedAt = [DateTime]::UtcNow; $script:WeekForm = $null })
    $script:WeekForm = $f
    if ($NoShow) { return }
    $null = $f.Handle; [SubNative]::RoundCorners($f.Handle); $f.PerformLayout()
    $wa = Get-NoteArea
    $f.Location = [System.Drawing.Point]::new($wa.Right - $f.Width - (Px 12), $wa.Bottom - $f.Height - (Px 12))
    $f.Show(); $f.Activate()
}
# One day of the chart, as words.
function Get-WeekDayText($d) {
    $nb = [string][char]0xA0   # (a time like "2h 32" never splits over two lines)
    $mv = $(if ($null -eq $d.Moved) { '' } else { ', {0}{1}min moving' -f [int][Math]::Round($d.Moved), $nb })
    if ($d.Sat -ge 1) { $mv += ', {0} sitting' -f (Format-Duration $d.Sat).Replace(' ', $nb) }
    $name = $(if ($d.Date.Date -eq (Get-Date).Date) { 'Today' } else { $d.Date.ToString('dddd d MMM') })
    '{0}: {1} done, {2} skipped, {3} snoozed{4}' -f $name, $d.Done, $d.Skipped, $d.Snoozed, $mv
}
# Highlights a day (0-6, -1 for none) and shows its details under the chart.
function Set-WeekDay([int]$i) {
    $script:WeekHover = $i
    if (-not $script:WeekFoot) { return }
    $txt = $(if ($i -ge 0) { Get-WeekDayText $script:WeekData.Days[$i] } else { $script:WeekFootText })
    if ($script:WeekFoot.Text -ne $txt) { $script:WeekFoot.Text = $txt; if ($i -ge 0) { Send-ScreenReaderNote $script:WeekFoot $txt } }
    $script:WeekChart.Invalidate()
}
function Format-Duration([double]$m) { if ([Math]::Round($m) -lt 60) { '{0} min' -f [int][Math]::Round($m) } else { Format-Minutes $m } }
# The daily-goal ring: a track, and an arc for the breaks done so far (green when the goal is reached).
function Draw-GoalRing($g, [int]$size, [int]$done, [int]$goal) {
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
    $pw = [single](Px 7); $r = [System.Drawing.RectangleF]::new($pw / 2 + 1, $pw / 2 + 1, $size - $pw - 2, $size - $pw - 2)
    $track = [System.Drawing.Pen]::new($C_Track, $pw)
    $g.DrawEllipse($track, $r)
    $frac = [Math]::Min(1.0, $done / [double]$goal)
    if ($frac -gt 0) {
        $col = $(if ($done -ge $goal) { $script:Accents[0] } else { $script:WeekBar })
        $arc = [System.Drawing.Pen]::new($col, $pw); $arc.StartCap = 'Round'; $arc.EndCap = 'Round'
        $g.DrawArc($arc, $r, [single]-90, [single](360 * $frac)); $arc.Dispose()
    }
    $fmt = [System.Drawing.StringFormat]::new(); $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
    $br = [System.Drawing.SolidBrush]::new($C_Text)
    if (-not $script:RingFont) { $script:RingFont = Fnt 12 'Bold' }
    $g.DrawString("$done", $script:RingFont, $br, [System.Drawing.RectangleF]::new(0, 0, $size, $size), $fmt)
    foreach ($o in @($track, $fmt, $br)) { $o.Dispose() }
}
function Draw-WeekChart($g, [int]$W, [int]$H) {
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
    $days = $script:WeekData.Days
    $top = Px 22; $bottom = $H - (Px 24); $plotH = $bottom - $top
    $max = [Math]::Max(1, ($days | Measure-Object Done -Maximum).Maximum)
    $slot = $W / 7.0
    $grid = [System.Drawing.Pen]::new((Mix-Color $C_Panel $C_Track 0.6), 1)
    $base = [System.Drawing.Pen]::new($C_Track, 1)
    $g.DrawLine($grid, 0, $top + $plotH / 2, $W, $top + $plotH / 2)     # one faint mid-line, then the baseline
    $g.DrawLine($base, 0, $bottom, $W, $bottom)
    $bar = [System.Drawing.SolidBrush]::new($script:WeekBar)
    $barHover = [System.Drawing.SolidBrush]::new((Mix-Color $script:WeekBar ([System.Drawing.Color]::White) 0.18))
    $hoverBg = [System.Drawing.SolidBrush]::new((Mix-Color $C_Panel $C_Track 0.35))
    $muted = [System.Drawing.SolidBrush]::new($C_Muted); $text = [System.Drawing.SolidBrush]::new($C_Text)
    if (-not $script:WeekFonts) { $script:WeekFonts = @((Fnt 8.5), (Fnt 8.5 'Bold'), (Fnt 9 'Bold')) }   # made once, reused on every redraw
    $fDay = $script:WeekFonts[0]; $fDayB = $script:WeekFonts[1]; $fVal = $script:WeekFonts[2]
    $center = [System.Drawing.StringFormat]::new(); $center.Alignment = 'Center'
    $best = $script:WeekData.Best
    for ($i = 0; $i -lt 7; $i++) {
        $d = $days[$i]; $cx = $slot * $i + $slot / 2
        if ($i -eq $script:WeekHover) { $g.FillRectangle($hoverBg, [single]($slot * $i + 2), [single]0, [single]($slot - 4), [single]$bottom) }
        $bw = [single][Math]::Min($slot * 0.42, (Px 26)); $bh = [single]($plotH * $d.Done / $max)
        if ($d.Done -gt 0) {
            $x = [single]($cx - $bw / 2); $y = [single]($bottom - $bh); $r = [single][Math]::Min((Px 4), $bh)
            $p = [System.Drawing.Drawing2D.GraphicsPath]::new()       # rounded at the top, flat on the baseline
            $p.AddArc($x, $y, 2 * $r, 2 * $r, 180, 90); $p.AddArc($x + $bw - 2 * $r, $y, 2 * $r, 2 * $r, 270, 90)
            $p.AddLine($x + $bw, [single]$bottom, $x, [single]$bottom); $p.CloseFigure()
            $g.FillPath($(if ($i -eq $script:WeekHover) { $barHover } else { $bar }), $p); $p.Dispose()
        }
        # numbers only on today and the best day (hover shows the rest)
        $isToday = $i -eq 6; $isBest = $best -and $d.Date -eq $best.Date
        if (($isToday -or $isBest -or $i -eq $script:WeekHover) -and ($d.Done -gt 0 -or $isToday)) {
            $g.DrawString("$($d.Done)", $fVal, $text, [System.Drawing.RectangleF]::new([single]($cx - $slot / 2), [single]($bottom - $bh - (Px 18)), [single]$slot, [single](Px 18)), $center)
        }
        $label = $(if ($isToday) { 'Today' } else { $d.Date.ToString('ddd') })
        $g.DrawString($label, $(if ($isToday) { $fDayB } else { $fDay }), $(if ($isToday) { $text } else { $muted }),
            [System.Drawing.RectangleF]::new([single]($cx - $slot / 2), [single]($bottom + (Px 5)), [single]$slot, [single](Px 18)), $center)
    }
    foreach ($o in @($grid, $base, $bar, $barHover, $hoverBg, $muted, $text, $center)) { $o.Dispose() }
}

# ---------------------------------------------------------------- heads-up popup
function New-WarnForm {
    $f = [QuietForm]::new()
    $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.ShowInTaskbar = $false; $f.TopMost = $true
    $f.BackColor = $C_Panel; $f.ForeColor = $C_Text
    $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
    $f.Padding = [System.Windows.Forms.Padding]::new((Px 18))

    $t = [System.Windows.Forms.TableLayoutPanel]::new()
    $t.AutoSize = $true; $t.AutoSizeMode = 'GrowAndShrink'; $t.ColumnCount = 1; $t.Dock = 'Fill'
    $t.BackColor = $C_Panel

    $script:WarnTitle = New-Label 'Stand-up in 1:00' (Fnt 16 'Bold') $script:Accents[0]
    $script:WarnTitle.Anchor = 'Left'
    $script:WarnSub = New-Label 'Wrap up what you are doing. A short break to stand and move is coming.' (Fnt 10.5) $C_Muted (Px 330)
    $script:WarnSub.Anchor = 'Left'; $script:WarnSub.TextAlign = 'MiddleLeft'

    $row = [System.Windows.Forms.FlowLayoutPanel]::new()
    $row.AutoSize = $true; $row.AutoSizeMode = 'GrowAndShrink'; $row.WrapContents = $false
    $row.Margin = [System.Windows.Forms.Padding]::new(0, (Px 10), 0, 0)
    $script:WarnNow = New-FlatButton 'Stand up now' $script:Accents[0] $C_Bg 10   # dark text on green: 8.3:1 (white was 2.2:1)
    $script:WarnNow.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 8), 0)
    $script:WarnSnooze = New-FlatButton (Get-SnoozeText) $C_Track $C_Text 10
    $script:WarnSnooze.Margin = [System.Windows.Forms.Padding]::new(0)
    $script:WarnNow.add_Click({ try { Start-Break; Update-Tray } catch { Write-Log "warn-now: $_" } })
    $script:WarnSnooze.add_Click({ try { Invoke-Snooze } catch { Write-Log "warn-snooze: $_" } })
    $row.Controls.Add($script:WarnNow); $row.Controls.Add($script:WarnSnooze)

    # countdown line that drains smoothly until the break
    $track = [System.Windows.Forms.Panel]::new()
    $track.Height = Px 4; $track.Anchor = 'Left, Right'; $track.BackColor = $C_Track
    $track.Margin = [System.Windows.Forms.Padding]::new(0, (Px 14), 0, 0)
    $script:WarnBarFill = [System.Windows.Forms.Panel]::new()
    $script:WarnBarFill.Dock = 'Left'; $script:WarnBarFill.BackColor = $script:Accents[0]
    $track.Controls.Add($script:WarnBarFill)
    $script:WarnBarTrack = $track

    $t.Controls.Add($script:WarnTitle, 0, 0)
    # a health tip under the message
    $script:WarnTip = New-Label ' ' (Fnt 9.5) (Rgb 196 201 211) (Px 330)
    $script:WarnTip.Anchor = 'Left'; $script:WarnTip.TextAlign = 'MiddleLeft'
    $script:WarnTip.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, 0)

    $t.Controls.Add($script:WarnSub, 0, 1)
    $t.Controls.Add($script:WarnTip, 0, 2)
    # the snooze shortcut, when there is one
    $script:WarnKeys = New-Label ' ' (Fnt 9) $C_Muted (Px 330)
    $script:WarnKeys.Anchor = 'Left'; $script:WarnKeys.TextAlign = 'MiddleLeft'; $script:WarnKeys.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, 0)
    $t.Controls.Add($row, 0, 3)
    $t.Controls.Add($script:WarnKeys, 0, 4)
    $t.Controls.Add($track, 0, 5)
    $f.Controls.Add($t)
    $script:WarnTrack = $track
    $script:WarnForm = $f
    # Drag it anywhere to move it out of the way; it opens there next time. (The buttons keep their own clicks.)
    $f.AccessibleDescription = 'Drag to move it. It opens in the same place next time.'
    foreach ($c in @($f, $t, $script:WarnTitle, $script:WarnSub, $script:WarnTip, $script:WarnKeys, $track, $script:WarnBarFill, $row)) {
        $c.Cursor = [System.Windows.Forms.Cursors]::SizeAll
        $c.add_MouseDown({ param($s, $e) if ($e.Button -eq 'Left') { Start-WarnDrag } })
        $c.add_MouseMove({ param($s, $e) Move-WarnDrag })
        $c.add_MouseUp({ param($s, $e) try { Stop-WarnDrag } catch { Write-Log "warn-drag: $_" } })
    }
}
# ---- you can drag the heads-up out of your way, and it remembers the spot
function Start-WarnDrag {
    $p = [System.Windows.Forms.Cursor]::Position
    $script:WarnDrag = @{ X = $p.X; Y = $p.Y; L = $script:WarnForm.Left; T = $script:WarnForm.Top; Moved = $false }
}
function Move-WarnDrag {
    $d = $script:WarnDrag; if (-not $d) { return }
    $p = [System.Windows.Forms.Cursor]::Position; $dx = $p.X - $d.X; $dy = $p.Y - $d.Y
    if (-not $d.Moved -and ([Math]::Abs($dx) + [Math]::Abs($dy)) -lt (Px 5)) { return }   # a small wobble is still a click
    $d.Moved = $true; $script:WarnSlideStart = $null
    $script:WarnForm.Location = [System.Drawing.Point]::new($d.L + $dx, $d.T + $dy)
}
function Stop-WarnDrag {
    $d = $script:WarnDrag; $script:WarnDrag = $null
    if (-not $d) { return }
    if ($d.Moved) {
        # remember where you put it, as a distance from the screen corner it is nearest to, so it stays put
        # even when the text inside makes it a little taller or shorter (and it works on any screen)
        $f = $script:WarnForm
        $wa = [System.Windows.Forms.Screen]::FromControl($f).WorkingArea
        $script:WarnArea = $wa
        $left = ($f.Left + $f.Width / 2) -lt ($wa.Left + $wa.Width / 2); $top = ($f.Top + $f.Height / 2) -lt ($wa.Top + $wa.Height / 2)
        $script:WarnSpot = @{ H = $(if ($left) { 'L' } else { 'R' }); X = [int]$(if ($left) { $f.Left - $wa.Left } else { $wa.Right - $f.Right })
                              V = $(if ($top) { 'T' } else { 'B' }); Y = [int]$(if ($top) { $f.Top - $wa.Top } else { $wa.Bottom - $f.Bottom }) }
        Set-WarnPosition
        Save-State
    }
}
# Where the heads-up goes: the spot you dragged it to, else the bottom-right corner; always fully on the screen.
function Set-WarnPosition([switch]$Slide) {
    $f = $script:WarnForm
    $wa = $(if ($script:WarnArea) { $script:WarnArea } else { Get-NoteArea })
    $sp = $(if ($script:WarnSpot) { $script:WarnSpot } else { @{ H = 'R'; X = (Px 16); V = 'B'; Y = (Px 16) } })
    $x = $(if ($sp.H -eq 'L') { $wa.Left + [int]$sp.X } else { $wa.Right - $f.Width - [int]$sp.X })
    $y = $(if ($sp.V -eq 'T') { $wa.Top + [int]$sp.Y } else { $wa.Bottom - $f.Height - [int]$sp.Y })
    $x = [Math]::Max($wa.Left, [Math]::Min($wa.Right - $f.Width, $x))         # always fully on the screen
    $y = [Math]::Max($wa.Top, [Math]::Min($wa.Bottom - $f.Height, $y))
    $script:WarnFinalY = $y
    $f.Location = [System.Drawing.Point]::new($x, $y + $(if ($Slide) { Get-SlidePx } else { 0 }))
}
function Show-Warning {
    $script:Phase = 'Warning'
    if (-not $script:WarnForm) { New-WarnForm }
    $script:WarnTip.Text = 'Tip: ' + (Get-NextTip)
    $script:WarnIsLong = Test-LongBreakDue
    $script:WarnSub.Text = $(if ($script:WarnIsLong) {
        'You have been at it for a while. A longer break ({0} min) is coming - a good time for a walk or some water.' -f $script:S.LongBreakMinutes
    } else { 'Wrap up what you are doing. A short break to stand and move is coming.' })
    if ($script:NaturalTaken -and -not $script:WarnIsLong) { $script:WarnSub.Text = 'Good moment to pause. A short break to stand and move is coming.' }   # started at a natural pause
    $pm = $script:PulledMeeting   # brought forward for a meeting? say so
    if ($pm -and $pm.Start -gt (Get-Date)) {
        $script:WarnSub.Text = 'Your {0} meeting ({1}) starts in {2} min - stand up now, before it.' -f $pm.Start.ToString('t'), $(if ($pm.Title.Length -gt 30) { $pm.Title.Substring(0, 29) + '...' } else { $pm.Title }), [int][Math]::Ceiling(($pm.Start - (Get-Date)).TotalMinutes)
    }
    $script:WarnBarShown = 1.0
    Update-Warning
    if ($script:Headless) { return }
    $null = $script:WarnForm.Handle
    [SubNative]::RoundCorners($script:WarnForm.Handle)
    $script:WarnForm.PerformLayout()
    $script:WarnArea = Get-NoteArea      # (stays on that screen until it closes)
    Set-WarnPosition -Slide
    $script:WarnForm.Show()
    Set-WarnPosition -Slide
    Send-ScreenReaderNote $script:WarnForm ($script:WarnTitle.Text + '. ' + $script:WarnSub.Text + ' ' + $script:WarnKeys.Text)
    $script:WarnSlideStart = [DateTime]::UtcNow   # slides up into place
    Start-Anim
    Play-Soft
}
function Update-Warning {
    if (-not $script:WarnForm) { return }
    $rem = Get-Remaining
    # the countdown ticks: the last ten seconds, or the whole heads-up if that's turned on
    if ($rem -gt 0 -and $script:WarnForm.Visible -and ($rem -le 10 -or $script:S.TickWholeHeadsUp)) { Play-Tick }
    $script:WarnTitle.Text = $(if ($script:WarnIsLong) { 'Longer break in ' } else { 'Stand-up in ' }) + (Format-Clock $rem)
    $script:WarnSnooze.Text = Get-SnoozeText
    $script:WarnSnooze.Enabled = $script:SnoozesUsed -lt [int]$script:S.MaxSnoozes
    $hk = Get-HotKeyText 2
    $keys = $(if ($hk -and $script:WarnSnooze.Enabled) { "$hk snoozes from any app" } else { '' })
    if ($script:WarnKeys.Text.Trim() -ne $keys) { $script:WarnKeys.Text = $(if ($keys) { $keys } else { ' ' }); $script:WarnKeys.Visible = [bool]$keys }
}
function Hide-Warning {
    if ($script:WarnForm -and $script:WarnForm.Visible) { $script:WarnForm.Hide() }
    $script:WarnArea = $null; $script:WarnDrag = $null
}
