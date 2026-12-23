# Tinop - SettingsWindow.ps1
# The Settings window (its pages), the Focus music window, the routine name box, and Tinop's small box for questions.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

# ---------------------------------------------------------------- a small box: a question, or one thing to know
# Dark like Tinop's other windows. With $yes, the word on the button that goes ahead ('Delete'), it asks: $true means yes.
# -Careful is for what you can't undo: Enter means Cancel. Without $yes it only tells you something: OK.
function Show-Box($owner, [string]$text, [string]$yes = '', [switch]$Careful) {
    $d = $null
    try {
        if (-not $script:IconGreen) { $script:IconGreen = New-MarkIcon $LogoGreen }                    # (a second Tinop has no tray icon yet)
        $d = [System.Windows.Forms.Form]::new()
        $d.Text = 'Tinop'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.Icon = $script:IconGreen
        $d.StartPosition = $(if ($owner) { 'CenterParent' } else { 'CenterScreen' }); $d.ShowInTaskbar = -not $owner       # (on its own it can be found again)
        $d.AutoSize = $true; $d.AutoSizeMode = 'GrowAndShrink'; $d.Padding = [System.Windows.Forms.Padding]::new((Px 16)); $d.Font = Fnt 10
        $p = [System.Windows.Forms.FlowLayoutPanel]::new(); $p.FlowDirection = 'TopDown'; $p.AutoSize = $true; $p.WrapContents = $false
        $p.Location = [System.Drawing.Point]::new((Px 14), (Px 12))
        $l = [System.Windows.Forms.Label]::new(); $l.Text = $text; $l.UseMnemonic = $false; $l.AutoSize = $true
        $l.MinimumSize = [System.Drawing.Size]::new((Px 260), 0); $l.MaximumSize = [System.Drawing.Size]::new((Px 380), 0)
        $l.Margin = [System.Windows.Forms.Padding]::new(0, (Px 4), 0, (Px 14))
        $bp = [System.Windows.Forms.FlowLayoutPanel]::new(); $bp.AutoSize = $true; $bp.FlowDirection = 'RightToLeft'; $bp.Anchor = 'Right'
        $go = [System.Windows.Forms.Button]::new(); $go.Text = $(if ($yes) { $yes } else { 'OK' }); $go.AutoSize = $true; $go.DialogResult = 'Yes'
        $bp.Controls.Add($go); $no = $go
        if ($yes) { $no = [System.Windows.Forms.Button]::new(); $no.Text = 'Cancel'; $no.AutoSize = $true; $no.DialogResult = 'Cancel'; $bp.Controls.Add($no) }
        $p.Controls.AddRange(@($l, $bp)); $d.Controls.Add($p)
        if (-not $Careful) { $go.Tag = 'primary' }
        $first = $(if ($Careful) { $no } else { $go })
        $d.AcceptButton = $first; $d.CancelButton = $no; $d.ActiveControl = $first
        Set-SettingsLook $d
        $d.AccessibleDescription = $text
        $d.add_Shown({ param($s, $e) $s.Activate(); Send-ScreenReaderNote $s $s.AccessibleDescription })
        if ($script:Headless) { $script:LastBox = $d; return [bool]$script:FakeYes }
        $r = $(if ($owner) { $d.ShowDialog($owner) } else { $d.ShowDialog() }); $d.Dispose()
        return $r -eq [System.Windows.Forms.DialogResult]::Yes
    } catch {
        if ($script:Headless) { throw }
        # Tinop's own box can't open: Windows' plain one asks instead (or you couldn't even close Tinop)
        Write-Log "box: $_"; try { $d.Dispose() } catch {}
        [System.Windows.Forms.MessageBox]::Show($text, 'Tinop', $(if ($yes) { 'YesNo' } else { 'OK' }), 'None', $(if ($Careful) { 'Button2' } else { 'Button1' })) -eq [System.Windows.Forms.DialogResult]::Yes
    }
}

# ---------------------------------------------------------------- settings window
# Asks for a name for a new routine. Returns the name, or nothing if cancelled.
function Read-RoutineName($owner) {
    $d = [System.Windows.Forms.Form]::new()
    $d.Text = 'Save as routine'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.StartPosition = 'CenterParent'; $d.ShowInTaskbar = $false; $d.Font = Fnt 10
    $d.AutoSize = $true; $d.AutoSizeMode = 'GrowAndShrink'; $d.Padding = [System.Windows.Forms.Padding]::new((Px 16))
    if ($script:IconGreen) { $d.Icon = $script:IconGreen }
    $p = [System.Windows.Forms.FlowLayoutPanel]::new(); $p.FlowDirection = 'TopDown'; $p.AutoSize = $true; $p.WrapContents = $false
    $l = [System.Windows.Forms.Label]::new(); $l.Text = 'Give this routine a name, like "Exam week" or "Night shift":'; $l.AutoSize = $true
    $tb = [System.Windows.Forms.TextBox]::new(); $tb.Width = Px 320; $tb.MaxLength = 30
    $tb.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, (Px 12))
    $bp = [System.Windows.Forms.FlowLayoutPanel]::new(); $bp.AutoSize = $true; $bp.FlowDirection = 'RightToLeft'; $bp.Anchor = 'Right'
    $ok = [System.Windows.Forms.Button]::new(); $ok.Text = 'Save'; $ok.AutoSize = $true; $ok.DialogResult = 'OK'; $ok.Tag = 'primary'
    $no = [System.Windows.Forms.Button]::new(); $no.Text = 'Cancel'; $no.AutoSize = $true; $no.DialogResult = 'Cancel'
    $bp.Controls.AddRange(@($ok, $no))
    $p.Controls.AddRange(@($l, $tb, $bp)); $p.Location = [System.Drawing.Point]::new((Px 14), (Px 12)); $d.Controls.Add($p)
    $d.AcceptButton = $ok; $d.CancelButton = $no
    $tb.AccessibleName = 'Routine name'
    Set-SettingsLook $d
    $r = $d.ShowDialog($owner); $name = $tb.Text; $d.Dispose()
    if ($r -eq [System.Windows.Forms.DialogResult]::OK -and $name.Trim()) { return $name.Trim() }
}

# The "Focus music" window: what to play and when. Returns $true when you saved.
function Show-MusicSettings($owner, [switch]$NoShow) {
    $f = [System.Windows.Forms.Form]::new()
    $f.Text = 'Tinop - Focus music'
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.ShowInTaskbar = $false
    $f.StartPosition = $(if ($owner) { 'CenterParent' } else { 'CenterScreen' })
    if ($script:IconGreen) { $f.Icon = $script:IconGreen }
    $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'; $f.Font = Fnt 10
    $f.Padding = [System.Windows.Forms.Padding]::new((Px 16))
    $t = [System.Windows.Forms.TableLayoutPanel]::new(); $t.AutoSize = $true; $t.AutoSizeMode = 'GrowAndShrink'; $t.ColumnCount = 1; $t.Dock = 'Fill'
    $hint = {
        param([string]$text)
        $l = [System.Windows.Forms.Label]::new(); $l.Text = $text; $l.AutoSize = $true; $l.UseMnemonic = $false
        $l.MaximumSize = [System.Drawing.Size]::new((Px 470), 0); $l.ForeColor = [System.Drawing.SystemColors]::GrayText
        $l.Margin = [System.Windows.Forms.Padding]::new(0, (Px 2), 0, (Px 10)); $l
    }
    $head = {
        param([string]$text)
        $l = [System.Windows.Forms.Label]::new(); $l.Text = $text; $l.AutoSize = $true; $l.Font = Fnt 10 'Bold'
        $l.Margin = [System.Windows.Forms.Padding]::new(0, (Px 4), 0, (Px 2)); $l
    }
    $indent = { param($ctl, [int]$top = 0, [int]$bottom = 0) $ctl.Margin = [System.Windows.Forms.Padding]::new((Px 22), (Px $top), 0, (Px $bottom)); $ctl }
    $flow = { $p = [System.Windows.Forms.FlowLayoutPanel]::new(); $p.AutoSize = $true; $p.WrapContents = $false; $p }
    $m = @{}
    $m.On = [System.Windows.Forms.CheckBox]::new(); $m.On.Text = 'Play my focus music'; $m.On.AutoSize = $true
    $m.On.Checked = [bool]$script:S.FocusMusicOn; $m.On.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 8))
    $t.Controls.Add($m.On)
    # everything below greys out while focus music is off
    $m.Body = [System.Windows.Forms.TableLayoutPanel]::new(); $m.Body.AutoSize = $true; $m.Body.AutoSizeMode = 'GrowAndShrink'; $m.Body.ColumnCount = 1
    $m.Body.Margin = [System.Windows.Forms.Padding]::new(0)
    $b = $m.Body
    $kind = Get-MusicKind ([string]$script:S.FocusMusic)
    $b.Controls.Add((& $head 'What to play'))

    # 1. music on this PC - Tinop plays it itself
    $m.KLocal = [System.Windows.Forms.RadioButton]::new(); $m.KLocal.Text = 'Music on this PC'; $m.KLocal.AutoSize = $true; $m.KLocal.Checked = ($kind -eq 'local')
    $b.Controls.Add($m.KLocal)
    $m.LocalRow = & $flow; [void](& $indent $m.LocalRow)
    $m.Local = [System.Windows.Forms.TextBox]::new(); $m.Local.Width = Px 290; $m.Local.AccessibleName = 'Music folder, song or playlist file'; $m.Local.Margin = [System.Windows.Forms.Padding]::new(0, (Px 2), (Px 6), 0)
    if ($kind -eq 'local') { $m.Local.Text = [string]$script:S.FocusMusic }
    $m.Folder = [System.Windows.Forms.Button]::new(); $m.Folder.Text = 'Folder...'; $m.Folder.AutoSize = $true; $m.Folder.Margin = [System.Windows.Forms.Padding]::new(0)
    $m.File = [System.Windows.Forms.Button]::new(); $m.File.Text = 'File...'; $m.File.AutoSize = $true; $m.File.Margin = [System.Windows.Forms.Padding]::new((Px 4), 0, 0, 0)
    $m.LocalRow.Controls.AddRange(@($m.Local, $m.Folder, $m.File))
    $b.Controls.Add($m.LocalRow)
    $m.LocalAbout = 'A folder (shuffled, subfolders too), a song or a playlist file. Tinop plays it itself.'
    $m.LocalHint = & $indent (& $hint $m.LocalAbout) 2 0
    $b.Controls.Add($m.LocalHint)
    $m.VolRow = & $flow; [void](& $indent $m.VolRow 0 6)
    $vl = [System.Windows.Forms.Label]::new(); $vl.Text = 'Volume'; $vl.AutoSize = $true; $vl.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), (Px 4), 0)
    $m.Vol = [System.Windows.Forms.TrackBar]::new()
    $m.Vol.Minimum = 0; $m.Vol.Maximum = 100; $m.Vol.TickFrequency = 10; $m.Vol.SmallChange = 5; $m.Vol.LargeChange = 10
    $m.Vol.Value = [Math]::Max(0, [Math]::Min(100, [int]$script:S.FocusMusicVolume)); $m.Vol.Width = Px 200
    $m.VolPct = [System.Windows.Forms.Label]::new(); $m.VolPct.AutoSize = $true; $m.VolPct.Text = '{0}%' -f $m.Vol.Value
    $m.VolPct.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 8), 0, 0)
    $m.VolRow.Controls.AddRange(@($vl, $m.Vol, $m.VolPct))
    $b.Controls.Add($m.VolRow)

    # 2. a playlist link - opened in its app or the browser
    $m.KLink = [System.Windows.Forms.RadioButton]::new(); $m.KLink.Text = 'A playlist link (YouTube Music, YouTube, Spotify...)'; $m.KLink.AutoSize = $true
    $m.KLink.Checked = ($kind -eq 'link'); $m.KLink.Margin = [System.Windows.Forms.Padding]::new(0, (Px 4), 0, 0)
    $b.Controls.Add($m.KLink)
    $m.Link = [System.Windows.Forms.TextBox]::new(); $m.Link.Width = Px 420; $m.Link.AccessibleName = 'Playlist link'; [void](& $indent $m.Link 2 0)
    if ($kind -eq 'link') { $m.Link.Text = [string]$script:S.FocusMusic }
    $b.Controls.Add($m.Link)
    $m.LinkHint = & $indent (& $hint '') 2 4
    $b.Controls.Add($m.LinkHint)

    # 3. whatever you played last
    $m.KLast = [System.Windows.Forms.RadioButton]::new(); $m.KLast.Text = 'Whatever I played last'; $m.KLast.AutoSize = $true
    $m.KLast.Checked = ($kind -eq 'last'); $m.KLast.Margin = [System.Windows.Forms.Padding]::new(0, (Px 4), 0, 0)
    $b.Controls.Add($m.KLast)
    $b.Controls.Add((& $indent (& $hint 'Presses play on whatever you last listened to, in any app.') 2 4))

    # start fresh or carry on (only for a folder or a link)
    $m.StartHead = & $head 'Each day'
    $b.Controls.Add($m.StartHead)
    $m.Fresh = [System.Windows.Forms.RadioButton]::new(); $m.Fresh.AutoSize = $true
    $m.Fresh.Text = 'Start from the top each day (a folder gets a new shuffle), then carry on after breaks'
    $m.Resume = [System.Windows.Forms.RadioButton]::new(); $m.Resume.Text = 'Always carry on where it left off'; $m.Resume.AutoSize = $true
    if ([string]$script:S.FocusMusicStart -eq 'resume') { $m.Resume.Checked = $true } else { $m.Fresh.Checked = $true }
    $m.StartBox = [System.Windows.Forms.FlowLayoutPanel]::new(); $m.StartBox.AutoSize = $true; $m.StartBox.FlowDirection = 'TopDown'; $m.StartBox.WrapContents = $false
    $m.StartBox.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 6))
    $m.StartBox.Controls.AddRange(@($m.Fresh, $m.Resume))
    $b.Controls.Add($m.StartBox)

    $b.Controls.Add((& $head 'When'))
    $m.When = [System.Windows.Forms.ComboBox]::new(); $m.When.DropDownStyle = 'DropDownList'; $m.When.Width = Px 330; $m.When.AccessibleName = 'When to play'; $m.When.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 6))
    foreach ($k in $script:MusicWhen.Keys) { [void]$m.When.Items.Add($script:MusicWhen[$k]) }
    $m.When.SelectedIndex = [Math]::Max(0, @($script:MusicWhen.Keys).IndexOf([string]$script:S.FocusMusicWhen))
    $b.Controls.Add($m.When)
    $m.WhenHint = & $hint ''
    $b.Controls.Add($m.WhenHint)
    $t.Controls.Add($b)

    $btns = [System.Windows.Forms.FlowLayoutPanel]::new(); $btns.AutoSize = $true; $btns.WrapContents = $false; $btns.Dock = 'Fill'
    $btns.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), 0, 0)
    $m.Try = [System.Windows.Forms.Button]::new(); $m.Try.Text = 'Try it now'; $m.Try.AutoSize = $true; $m.Try.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 60), 0)
    $ok = [System.Windows.Forms.Button]::new(); $ok.Text = 'Sa&ve'; $ok.AutoSize = $true; $ok.Tag = 'primary'
    $cancel = [System.Windows.Forms.Button]::new(); $cancel.Text = 'Cancel'; $cancel.AutoSize = $true; $cancel.DialogResult = 'Cancel'
    $m.Vol.AccessibleName = 'Music volume'
    $btns.Controls.AddRange(@($m.Try, $ok, $cancel))
    $t.Controls.Add($btns)
    $f.Controls.Add($t); $f.AcceptButton = $ok; $f.CancelButton = $cancel
    $script:MusicCtl = $m

    # what's chosen, as the one setting it's saved in
    $m.GetTarget = {
        $mc = $script:MusicCtl
        if ($mc.KLocal.Checked) { $mc.Local.Text.Trim().Trim('"') } elseif ($mc.KLink.Checked) { $mc.Link.Text.Trim().Trim('"') } else { '' }
    }
    # show only what applies to the choice
    $sync = {
        $mc = $script:MusicCtl
        # (only the things you can click grey out; the explanations stay as they are, so they don't turn darker)
        $on = $mc.On.Checked; $mc.MusicOff = -not $on
        foreach ($c in @($mc.KLocal, $mc.KLink, $mc.KLast, $mc.StartBox, $mc.When)) { $c.Enabled = $on }
        $mc.LocalRow.Enabled = $on -and $mc.KLocal.Checked; $mc.VolRow.Enabled = $on -and $mc.KLocal.Checked
        $mc.Link.Enabled = $on -and $mc.KLink.Checked
        $mc.LocalHint.Text = $mc.LocalAbout; $mc.LinkHint.Text = Get-MusicLinkHint $mc.Link.Text
        if ($mc.Wrong) { $mc.Wrong.ForeColor = Get-HintColor; $mc.Wrong = $null }             # (what stopped Save is gone once you change something)
        $mc.WhenHint.Text = Get-MusicWhenHint @($script:MusicWhen.Keys)[[Math]::Max(0, $mc.When.SelectedIndex)]
        $both = -not $mc.KLast.Checked
        $mc.StartHead.Visible = $both; $mc.StartBox.Visible = $both
    }
    $script:SyncMusic = $sync
    & $sync
    Set-SettingsLook $f
    $f.add_Shown({ param($s, $e) $s.Activate() })
    foreach ($c in @($m.On, $m.KLocal, $m.KLink, $m.KLast)) { $c.add_CheckedChanged({ & $script:SyncMusic }) }
    foreach ($c in @($m.Link, $m.Local)) { $c.add_TextChanged({ & $script:SyncMusic }) }
    $m.When.add_SelectedIndexChanged({ & $script:SyncMusic })
    $m.Vol.add_ValueChanged({
        $mc = $script:MusicCtl; $mc.VolPct.Text = '{0}%' -f $mc.Vol.Value
        Set-FolderMusicVolume $mc.Vol.Value   # hear it while sliding
    })
    $m.File.add_Click({
        $d = [System.Windows.Forms.OpenFileDialog]::new()
        $d.Title = 'Pick a song or a playlist file'
        $d.Filter = 'Music and playlists|*.mp3;*.m4a;*.aac;*.wav;*.flac;*.wma;*.ogg;*.opus;*.m3u;*.m3u8|All files|*.*'
        if ($d.ShowDialog() -eq 'OK') { $script:MusicCtl.Local.Text = $d.FileName }
        $d.Dispose()
    })
    $m.Folder.add_Click({
        $d = [System.Windows.Forms.FolderBrowserDialog]::new()
        $d.Description = 'Pick a folder of music. Tinop plays the songs in it (and its subfolders), shuffled.'
        if ($d.ShowDialog() -eq 'OK') { $script:MusicCtl.Local.Text = $d.SelectedPath }
        $d.Dispose()
    })
    # Save checks the choice is complete first
    $ok.add_Click({
        param($s, $e)
        $mc = $script:MusicCtl; $target = & $mc.GetTarget
        $problem = $(if (-not $mc.On.Checked) { $null }
            elseif ($mc.KLocal.Checked -and -not (Test-MusicFolder $target)) { 'Pick a folder of music, a song or a playlist file on this PC (Folder... or File...).' }
            elseif ($mc.KLink.Checked -and -not $target) { 'Paste a playlist link, or choose another option.' }
            elseif ($mc.KLink.Checked -and -not (Test-MusicLink $target)) { "That link won't work. In the app or website: Share > Copy link, then paste it here." })
        if ($problem) {                                                                      # said right under the field, in place of its hint
            $field = $mc.Link; $mc.Wrong = $mc.LinkHint
            if ($mc.KLocal.Checked) { $field = $mc.Local; $mc.Wrong = $mc.LocalHint }
            $mc.Wrong.Text = $problem; $mc.Wrong.ForeColor = Get-ErrorColor
            [void]$field.Focus(); Send-ScreenReaderNote $mc.Wrong $problem; return
        }
        $s.FindForm().DialogResult = [System.Windows.Forms.DialogResult]::OK
    })
    $m.Try.add_Click({
        $mc = $script:MusicCtl
        $old = $script:S.FocusMusicVolume; $script:S.FocusMusicVolume = $mc.Vol.Value   # try it at the volume on the slider
        try { Request-FocusMusic 'try' (& $mc.GetTarget) $(if ($mc.Resume.Checked) { 'resume' } else { 'playlist' }) } catch { Write-Log "focus music try: $_" }
        $script:S.FocusMusicVolume = $old
    })
    if ($NoShow) { $script:LastMusicForm = $f; return }
    $r = $(if ($owner) { $f.ShowDialog($owner) } else { $f.ShowDialog() })
    $saved = $r -eq [System.Windows.Forms.DialogResult]::OK
    if ($saved) {
        $script:S.FocusMusicOn = [bool]$m.On.Checked
        $script:S.FocusMusic = & $m.GetTarget
        $script:S.FocusMusicWhen = @($script:MusicWhen.Keys)[[Math]::Max(0, $m.When.SelectedIndex)]
        $script:S.FocusMusicStart = $(if ($m.Resume.Checked) { 'resume' } else { 'playlist' })
        $script:S.FocusMusicVolume = [int]$m.Vol.Value
        Save-Settings
    }
    Set-FolderMusicVolume ([int]$script:S.FocusMusicVolume)   # Cancel puts the volume back
    $f.Dispose()
    $saved
}

# ---- the look: Tinop's dark colours, or Windows' own when high contrast is on
function Test-HighContrast { if ($script:Headless) { return [bool]$script:FakeHighContrast }; [System.Windows.Forms.SystemInformation]::HighContrast }
$script:C_Error = Rgb 255 128 112     # error text on the dark panel (6:1)
function Get-HintColor { if (Test-HighContrast) { [System.Drawing.SystemColors]::ControlText } else { $C_Muted } }
function Get-ErrorColor { if (Test-HighContrast) { [System.Drawing.SystemColors]::ControlText } else { $script:C_Error } }
# Dresses a Settings window and everything in it. Hint text (made in GrayText) turns to the hint colour; with high
# contrast on, everything else is left as Windows draws it. Tab buttons (Tag 'tab') style themselves.
# Greyed-out text: WinForms draws it etched (with a white shadow) or nearly black on a dark page. On Tinop's dark
# look, a check box, radio button or label that is switched off has its words drawn again in a dimmed grey (4:1).
$script:DimPaint = {
    param($s, $e)
    if ($s.Enabled) { return }
    $p = $s; while ($p -and $p.BackColor.A -lt 255) { $p = $p.Parent }
    $back = $(if ($p) { $p.BackColor } else { $C_Panel })
    $x = 0; $flags = [System.Windows.Forms.TextFormatFlags]'NoPrefix, Left, VerticalCenter, SingleLine'
    if ($s -is [System.Windows.Forms.CheckBox]) { $x = [System.Windows.Forms.CheckBoxRenderer]::GetGlyphSize($e.Graphics, 'UncheckedNormal').Width + 3 }
    elseif ($s -is [System.Windows.Forms.RadioButton]) { $x = [System.Windows.Forms.RadioButtonRenderer]::GetGlyphSize($e.Graphics, 'UncheckedNormal').Width + 3 }
    else { $flags = [System.Windows.Forms.TextFormatFlags]'NoPrefix, Left, Top, WordBreak' }
    $r = [System.Drawing.Rectangle]::new($x, 0, $s.Width - $x, $s.Height)
    $br = [System.Drawing.SolidBrush]::new($back); $e.Graphics.FillRectangle($br, $r); $br.Dispose()
    [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $s.Text, $s.Font, $r, (Mix-Color $C_Muted $back 0.25), $flags)
}
function Set-SettingsLook($root) {
    $hc = Test-HighContrast
    if (-not $hc) { $root.BackColor = $C_Bg; $root.ForeColor = $C_Text }
    $all = [System.Collections.Generic.List[object]]::new(); $todo = [System.Collections.Stack]::new(); $todo.Push($root)
    while ($todo.Count) { $x = $todo.Pop(); $all.Add($x); if ($x -isnot [System.Windows.Forms.NumericUpDown]) { foreach ($ch in $x.Controls) { $todo.Push($ch) } } }
    foreach ($x in $all) {
        if (-not $hc -and $x.Tag -ne 'tab' -and ($x -is [System.Windows.Forms.Label] -or $x -is [System.Windows.Forms.CheckBox] -or $x -is [System.Windows.Forms.RadioButton])) { $x.add_Paint($script:DimPaint) }
        if ($x -is [System.Windows.Forms.Label]) { if ($x.ForeColor -eq [System.Drawing.SystemColors]::GrayText) { $x.ForeColor = Get-HintColor }; continue }
        if ($x -is [System.Windows.Forms.TrackBar]) {   # (can't be see-through: take the colour behind it)
            $p = $x.Parent; while ($p -and $p.BackColor.A -lt 255) { $p = $p.Parent }
            if ($p) { $x.BackColor = $p.BackColor }; continue
        }
        if ($hc -or $x.Tag -eq 'tab') { continue }
        if ($x -is [System.Windows.Forms.TextBox] -or $x -is [System.Windows.Forms.NumericUpDown]) { $x.BackColor = $C_Bg; $x.ForeColor = $C_Text; $x.BorderStyle = 'FixedSingle' }
        elseif ($x -is [System.Windows.Forms.ComboBox]) { $x.FlatStyle = 'Flat'; $x.BackColor = $C_Bg; $x.ForeColor = $C_Text }
        elseif ($x -is [System.Windows.Forms.Button]) {
            $back = $(if ($x.Tag -eq 'primary') { $script:Accents[0] } else { $C_Track })
            $x.FlatStyle = 'Flat'; $x.BackColor = $back; $x.ForeColor = $(if ($x.Tag -eq 'primary') { $C_Bg } else { $C_Text })   # dark on green: 8.3:1
            $x.FlatAppearance.BorderColor = Mix-Color $back ([System.Drawing.Color]::White) 0.18
            $x.FlatAppearance.MouseOverBackColor = Mix-Color $back ([System.Drawing.Color]::White) 0.12
            $x.FlatAppearance.MouseDownBackColor = Mix-Color $back ([System.Drawing.Color]::Black) 0.18
            # keyboard focus: a 2 px gold-sun ring, like the break screen (the usual dotted box is hard to see on dark)
            $x.add_GotFocus({ param($s, $e) $s.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(248, 220, 58); $s.FlatAppearance.BorderSize = 2 })
            $x.add_LostFocus({ param($s, $e) $s.FlatAppearance.BorderColor = Mix-Color $s.BackColor ([System.Drawing.Color]::White) 0.18; $s.FlatAppearance.BorderSize = 1 })
        }
        # (check boxes and radio buttons keep Windows' own box: white with a blue tick reads clearly on the dark page)
    }
    if (-not $hc -and -not $script:Headless) { try { [SubNative]::DarkTitle($root.Handle) } catch {} }
}

# Reasons Save can't go ahead yet (or '' when it can).
function Get-HoursProblem([bool]$on, [string]$a, [string]$b) {
    if (-not $on) { return '' }
    $x = [TimeSpan]::Zero; $y = [TimeSpan]::Zero
    if (-not [TimeSpan]::TryParse($a, [ref]$x) -or -not [TimeSpan]::TryParse($b, [ref]$y)) { return 'Please pick the times to start and stop reminding you.' }
    if ($x -eq $y) { return 'The start and end times are the same. Pick two different times (an end before the start, like 22:00 to 02:00, runs overnight).' }
    ''
}
function Get-CalendarProblem([bool]$on, [string]$url) {
    if (-not $on -or (ConvertTo-CalendarUrl $url)) { return '' }
    if (-not $url.Trim()) { return 'Paste your calendar''s private link, or turn off "Plan breaks around my calendar".' }
    'That calendar link won''t work: use the private link that starts with https:// (or webcal://).'
}

function Show-Settings([switch]$FirstRun, [switch]$NoShow) {
    if ($script:SettingsOpen) { return }
    $hc = Test-HighContrast
    $f = [System.Windows.Forms.Form]::new()
    $f.Text = "Tinop $TinopVersion - Settings"
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'; $f.KeyPreview = $true
    if ($script:IconGreen) { $f.Icon = $script:IconGreen }
    $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
    $f.Font = Fnt 10
    $f.Padding = [System.Windows.Forms.Padding]::new((Px 16))
    $pageBack = $(if ($hc) { [System.Drawing.SystemColors]::Window } else { $C_Panel })

    # Layout: (a welcome line on first run), a row of tabs - Schedule, Breaks, Habits, Sounds & music - over the
    # page they show, then "start with Windows" and the Save / Cancel buttons. $add puts a row into the current page ($t).
    $outer = [System.Windows.Forms.TableLayoutPanel]::new()
    $outer.AutoSize = $true; $outer.AutoSizeMode = 'GrowAndShrink'; $outer.ColumnCount = 1; $outer.Dock = 'Fill'
    $strip = [System.Windows.Forms.FlowLayoutPanel]::new(); $strip.AutoSize = $true; $strip.WrapContents = $false; $strip.Margin = [System.Windows.Forms.Padding]::new(0)
    $strip.AccessibleRole = 'PageTabList'; $strip.AccessibleName = 'Settings pages'
    $pagesHost = [System.Windows.Forms.Panel]::new(); $pagesHost.Margin = [System.Windows.Forms.Padding]::new(0); $pagesHost.BackColor = $pageBack
    $strip.Font = $f.Font; $pagesHost.Font = $f.Font     # set now, so the pages are measured in the font they'll be shown in
    $tables = [System.Collections.ArrayList]::new(); $pages = [System.Collections.ArrayList]::new(); $radios = [System.Collections.ArrayList]::new()
    # a tab is a button you can click, reach with its underlined letter (Alt+S...), or move along with the arrow keys
    $newTab = {
        param([string]$title)
        $rb = [System.Windows.Forms.RadioButton]::new(); $rb.Appearance = 'Button'; $rb.AutoSize = $true; $rb.Text = $title; $rb.Tag = 'tab'
        $rb.TextAlign = 'MiddleCenter'; $rb.Padding = [System.Windows.Forms.Padding]::new((Px 10), (Px 3), (Px 10), (Px 3)); $rb.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 2), 0)
        $rb.AccessibleRole = 'PageTab'; $rb.Name = [string]$radios.Count
        if (-not $hc) {
            $rb.FlatStyle = 'Flat'; $rb.FlatAppearance.BorderSize = 0; $rb.BackColor = $C_Bg; $rb.ForeColor = $C_Muted
            $rb.FlatAppearance.CheckedBackColor = $C_Panel; $rb.FlatAppearance.MouseOverBackColor = Mix-Color $C_Bg $C_Panel 0.5
        }
        $rb.add_CheckedChanged({ param($s, $e) if ($s.Checked) { & $script:ShowSettingsTab ([int]$s.Name) } })
        $pg = [System.Windows.Forms.Panel]::new(); $pg.BackColor = $pageBack; $pg.Visible = $false; $pg.Location = [System.Drawing.Point]::new(0, 0)
        $pg.AutoScrollMargin = [System.Drawing.Size]::new(0, (Px 12))
        $tb = [System.Windows.Forms.TableLayoutPanel]::new()
        # not docked, so it can be measured at its natural size (see "every page the same size" below)
        $tb.AutoSize = $true; $tb.AutoSizeMode = 'GrowAndShrink'; $tb.ColumnCount = 2
        $tb.Location = [System.Drawing.Point]::new((Px 14), (Px 12))
        $tb.BackColor = [System.Drawing.Color]::Transparent
        $pg.Controls.Add($tb); $pagesHost.Controls.Add($pg); $strip.Controls.Add($rb)
        [void]$tables.Add($tb); [void]$pages.Add($pg); [void]$radios.Add($rb)
        $script:SetRow = 0
        $tb
    }
    $script:SetTabs = @{ Radios = $radios; Pages = $pages }
    $script:ShowSettingsTab = {
        param([int]$i)
        $st = $script:SetTabs
        for ($j = 0; $j -lt $st.Pages.Count; $j++) {
            $on = $j -eq $i
            $st.Pages[$j].Visible = $on
            if ($st.Radios[$j].Checked -ne $on) { $st.Radios[$j].Checked = $on }
            if (-not (Test-HighContrast)) { $st.Radios[$j].ForeColor = $(if ($on) { $C_Text } else { $C_Muted }) }
        }
        $script:SettingsTab = $i
    }
    # (Ctrl+Tab and Ctrl+Shift+Tab move between the pages too, as in any tabbed window)
    $f.add_KeyDown({
        param($s, $e)
        if ($e.Control -and $e.KeyCode -eq [System.Windows.Forms.Keys]::Tab) {
            $n = $script:SetTabs.Pages.Count
            & $script:ShowSettingsTab (($script:SettingsTab + $(if ($e.Shift) { $n - 1 } else { 1 })) % $n)
            [void]$script:SetTabs.Radios[$script:SettingsTab].Focus(); $e.Handled = $true
        }
    })
    $add = {
        param($left, $right, [int]$indent = 0)
        if ($left -is [string]) {
            $lbl = [System.Windows.Forms.Label]::new(); $lbl.Text = $left; $lbl.AutoSize = $true
            $lbl.Anchor = 'Left'; $lbl.Margin = [System.Windows.Forms.Padding]::new((Px $indent), (Px 6), (Px 12), (Px 6))
            $t.Controls.Add($lbl, 0, $script:SetRow)
            $t.Controls.Add($right, 1, $script:SetRow)
            # the field is named after its label, for screen readers
            $fields = $(if ($right -is [System.Windows.Forms.FlowLayoutPanel]) { @($right.Controls) } else { @($right) })
            foreach ($x in $fields) { if ($x -isnot [System.Windows.Forms.Label] -and -not $x.AccessibleName) { $x.AccessibleName = $left } }
        } else {
            $t.Controls.Add($left, 0, $script:SetRow)
            $t.SetColumnSpan($left, 2)
        }
        $script:SetRow++
    }
    $heading = {
        param([string]$text, [int]$top = 16)
        $l = [System.Windows.Forms.Label]::new(); $l.Text = $text; $l.AutoSize = $true; $l.Font = Fnt 10.5 'Bold'; $l.UseMnemonic = $false
        $l.Margin = [System.Windows.Forms.Padding]::new(0, (Px $top), 0, (Px 2))
        $l
    }
    $num = {
        param([int]$min, [int]$max, $val)
        $n = [System.Windows.Forms.NumericUpDown]::new()
        $n.Minimum = $min; $n.Maximum = $max; $n.Value = [Math]::Min($max, [Math]::Max($min, [int]$val))
        $n.Width = Px 70; $n.Anchor = 'Left'
        $n
    }
    # a number with its unit after it ("30 min")
    $unit = {
        param($ctl, [string]$u)
        $p = [System.Windows.Forms.FlowLayoutPanel]::new(); $p.AutoSize = $true; $p.WrapContents = $false; $p.Anchor = 'Left'; $p.Margin = [System.Windows.Forms.Padding]::new(0)
        $ctl.Margin = [System.Windows.Forms.Padding]::new(0, (Px 3), 0, (Px 3))
        $l = [System.Windows.Forms.Label]::new(); $l.Text = $u; $l.AutoSize = $true; $l.Margin = [System.Windows.Forms.Padding]::new((Px 6), (Px 6), 0, 0)
        $p.Controls.AddRange(@($ctl, $l)); $p
    }
    $chk = {
        param([string]$text, [bool]$val)
        $c = [System.Windows.Forms.CheckBox]::new(); $c.Text = $text; $c.Checked = $val; $c.AutoSize = $true
        $c.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), 0, (Px 2))
        $c
    }
    $small = {
        param([string]$text, [int]$left = 4, [int]$right = 4)
        $l = [System.Windows.Forms.Label]::new(); $l.Text = $text; $l.AutoSize = $true; $l.Margin = [System.Windows.Forms.Padding]::new((Px $left), (Px 6), (Px $right), 0); $l
    }
    $rowOf = {
        param([int]$top = 8, [int]$left = 0)
        $p = [System.Windows.Forms.FlowLayoutPanel]::new(); $p.AutoSize = $true; $p.WrapContents = $false; $p.Margin = [System.Windows.Forms.Padding]::new((Px $left), (Px $top), 0, 0); $p
    }
    $lead = { param($c) $c.Margin = [System.Windows.Forms.Padding]::new(0, (Px 3), (Px 6), 0); $c }   # a check box that starts a sentence
    # times of day, every quarter of an hour (and the one you had, if it's in between)
    $timeBox = {
        param([string]$val, [string]$name)
        $cb = [System.Windows.Forms.ComboBox]::new(); $cb.DropDownStyle = 'DropDownList'; $cb.Width = Px 84; $cb.MaxDropDownItems = 12; $cb.AccessibleName = $name
        $times = [System.Collections.Generic.List[string]]::new()
        for ($m = 0; $m -lt 1440; $m += 15) { $times.Add(('{0:00}:{1:00}' -f [int][Math]::Floor($m / 60), ($m % 60))) }
        $x = [TimeSpan]::Zero; $v = '07:00'
        if ([TimeSpan]::TryParse($val, [ref]$x) -and $x.TotalMinutes -lt 1440) { $v = '{0:00}:{1:00}' -f $x.Hours, $x.Minutes; if (-not $times.Contains($v)) { $times.Add($v); $times.Sort() } }
        $cb.Items.AddRange([object[]]$times.ToArray()); $cb.SelectedItem = $v
        $cb
    }

    if ($FirstRun) {
        $hello = [System.Windows.Forms.Label]::new()
        $hello.Text = "Welcome! I'll remind you to stand up and move. Pick a schedule that works for you - you can change it any time by right-clicking the T icon near the clock."
        $hello.AutoSize = $true; $hello.MaximumSize = [System.Drawing.Size]::new((Px 460), 0); $hello.UseMnemonic = $false
        $hello.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 12))
        [void]$outer.Controls.Add($hello)
    }
    $c = @{}
    # ---- Schedule
    $t = & $newTab '&Schedule'
    # routine: a ready-made rhythm that fills in the schedule below, or Custom
    $c.Routine = [System.Windows.Forms.ComboBox]::new(); $c.Routine.DropDownStyle = 'DropDownList'; $c.Routine.Width = Px 190
    $c.Routine.MaxDropDownItems = 20
    & $add 'Routine' $c.Routine
    $c.About = [System.Windows.Forms.Label]::new(); $c.About.AutoSize = $true; $c.About.MaximumSize = [System.Drawing.Size]::new((Px 560), 0)
    $c.About.ForeColor = [System.Drawing.SystemColors]::GrayText; $c.About.UseMnemonic = $false
    $c.About.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 4))
    & $add $c.About $null
    $rb = [System.Windows.Forms.FlowLayoutPanel]::new(); $rb.AutoSize = $true; $rb.WrapContents = $false
    $rb.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 8))
    $c.SaveAs = [System.Windows.Forms.Button]::new(); $c.SaveAs.Text = 'Save as routine...'; $c.SaveAs.AutoSize = $true
    $c.SaveAs.Margin = [System.Windows.Forms.Padding]::new(0)
    $c.DelRoutine = [System.Windows.Forms.Button]::new(); $c.DelRoutine.Text = 'Delete routine'; $c.DelRoutine.AutoSize = $true
    $c.DelRoutine.Margin = [System.Windows.Forms.Padding]::new((Px 6), 0, 0, 0)
    $rb.Controls.AddRange(@($c.SaveAs, $c.DelRoutine))
    & $add $rb $null
    $c.Interval = & $num 10 180 $script:S.IntervalMinutes;  & $add 'Remind me to stand every' (& $unit $c.Interval 'min')
    $c.Break    = & $num 1 15 $script:S.BreakMinutes;       & $add 'Break length' (& $unit $c.Break 'min')
    # every few stand-ups, a longer break
    $lb = & $rowOf 4
    $c.LongOn = & $lead (& $chk 'Every' ([bool]$script:S.LongBreakOn))
    $c.LongEvery = & $num 2 12 $script:S.LongBreakEvery; $c.LongEvery.Width = Px 52; $c.LongEvery.AccessibleName = 'Stand-ups before a longer break'
    $c.LongMin = & $num 3 60 $script:S.LongBreakMinutes; $c.LongMin.Width = Px 52; $c.LongMin.AccessibleName = 'Longer break length, in minutes'
    $lb.Controls.AddRange(@($c.LongOn, $c.LongEvery, (& $small 'stand-ups, take a longer break of'), $c.LongMin, (& $small 'min' 4 0)))
    & $add $lb $null
    # keep the routine picker and the schedule numbers in step with each other
    # fills the picker (Tinop's routines, then yours, then Custom) and selects whatever the numbers match
    $showRoutine = {
        param($cc)
        $script:RoutineSync = $true
        $all = Get-AllRoutines
        $script:RoutineKeys = @($all.Keys)
        $cc.Routine.BeginUpdate(); $cc.Routine.Items.Clear()
        foreach ($k in $script:RoutineKeys) { [void]$cc.Routine.Items.Add($(if ($all[$k].Mine) { $all[$k].Name + '  (yours)' } else { $all[$k].Name })) }
        [void]$cc.Routine.Items.Add('Custom'); $cc.Routine.EndUpdate()
        $key = Get-RoutineKey $cc.Interval.Value $cc.Break.Value $cc.LongOn.Checked $cc.LongEvery.Value $cc.LongMin.Value
        if ($key -eq 'custom') { $cc.Routine.SelectedIndex = $cc.Routine.Items.Count - 1; $cc.About.Text = $script:CustomAbout }
        else { $cc.Routine.SelectedIndex = $script:RoutineKeys.IndexOf($key); $cc.About.Text = $all[$key].About }
        $cc.SaveAs.Enabled = ($key -eq 'custom')
        $cc.DelRoutine.Visible = ($key -like 'my:*')
        $script:RoutineSync = $false
    }
    & $showRoutine $c
    $script:ShowRoutine = $showRoutine
    $c.Routine.add_SelectedIndexChanged({
        if ($script:RoutineSync) { return }
        $cc = $script:SetCtl; $i = $cc.Routine.SelectedIndex
        if ($i -lt 0 -or $i -ge $script:RoutineKeys.Count) {
            $cc.About.Text = $script:CustomAbout; $cc.SaveAs.Enabled = $true; $cc.DelRoutine.Visible = $false; return
        }
        $key = $script:RoutineKeys[$i]; $r = (Get-AllRoutines)[$key]
        $script:RoutineSync = $true
        $cc.Interval.Value = $r.Interval; $cc.Break.Value = $r.Break
        $cc.LongOn.Checked = $r.LongOn; $cc.LongEvery.Value = $r.LongEvery; $cc.LongMin.Value = $r.LongMin
        $cc.About.Text = $r.About
        $cc.SaveAs.Enabled = $false; $cc.DelRoutine.Visible = [bool]$r.Mine
        $script:RoutineSync = $false
    })
    $c.SaveAs.add_Click({
        param($s, $e)
        $cc = $script:SetCtl
        $name = Read-RoutineName $s.FindForm()
        if (-not $name) { return }
        if ((Get-MyRoutines | Where-Object { $_.Name -eq $name.Trim() })) {
            if (-not (Show-Box $s.FindForm() "You already have a routine called '$($name.Trim())'. Replace it?" 'Replace')) { return }
        }
        $err = Save-MyRoutine $name $cc.Interval.Value $cc.Break.Value $cc.LongOn.Checked $cc.LongEvery.Value $cc.LongMin.Value
        if ($err) { [void](Show-Box $s.FindForm() $err); return }
        & $script:ShowRoutine $cc
    })
    $c.DelRoutine.add_Click({
        param($s, $e)
        $cc = $script:SetCtl; $i = $cc.Routine.SelectedIndex
        if ($i -lt 0 -or $i -ge $script:RoutineKeys.Count -or $script:RoutineKeys[$i] -notlike 'my:*') { return }
        $name = $script:RoutineKeys[$i].Substring(3)
        if (-not (Show-Box $s.FindForm() "Delete your routine '$name'? Your current numbers stay as they are." 'Delete' -Careful)) { return }
        Remove-MyRoutine $name
        & $script:ShowRoutine $cc
    })
    $onNumbers = { if (-not $script:RoutineSync) { & $script:ShowRoutine $script:SetCtl } }
    foreach ($n in @($c.Interval, $c.Break, $c.LongEvery, $c.LongMin)) { $n.add_ValueChanged($onNumbers) }
    $c.LongOn.add_CheckedChanged($onNumbers)
    $c.Warn     = & $num 0 300 $script:S.WarnSeconds;       & $add 'Heads-up before a break' (& $unit $c.Warn 'sec (0 for none)')
    # active hours
    $hrs = & $rowOf 8
    $c.Hours = & $lead (& $chk 'Only remind me between' ([bool]$script:S.ActiveHoursOn))
    $c.Start = & $timeBox ([string]$script:S.ActiveStart) 'Reminders start at'
    $c.End = & $timeBox ([string]$script:S.ActiveEnd) 'Reminders stop at'
    $hrs.Controls.AddRange(@($c.Hours, $c.Start, (& $small 'and'), $c.End))
    & $add $hrs $null

    # ---- Breaks: snoozing, being away, calls, the calendar
    $t = & $newTab '&Breaks'
    $c.Snooze   = & $num 1 30 $script:S.SnoozeMinutes;      & $add 'Snooze length' (& $unit $c.Snooze 'min')
    $c.MaxSn    = & $num 0 5 $script:S.MaxSnoozes;          & $add 'Snoozes allowed before each break' $c.MaxSn
    $c.Idle     = & $num 1 30 $script:S.IdleResetMinutes;   & $add 'Away from the PC this long counts as a break' (& $unit $c.Idle 'min')
    $c.Away  = & $chk 'Pause the break timer while I work in another app' ([bool]$script:S.AwayOnlyCountdown); & $add $c.Away $null
    $c.Busy  = & $chk 'Wait while I am on a call or using a full-screen app (presentations, games, videos)' ([bool]$script:S.HoldWhenBusy); & $add $c.Busy $null
    $c.AllScr = & $chk 'Show the full break screen on every monitor (off: the other monitors are just dimmed)' ([bool]$script:S.BreakAllScreens); & $add $c.AllScr $null
    $c.Natural = & $chk 'Start breaks at a natural pause - when I stop typing or switch apps - up to 3 minutes early' ([bool]$script:S.NaturalPause); & $add $c.Natural $null
    $c.Tips = & $chk 'Show a health tip halfway between breaks' ([bool]$script:S.TipsOn); & $add $c.Tips $null
    # calendar: take breaks before meetings, never during them
    & $add (& $heading 'Calendar') $null
    $c.CalOn = & $chk 'Plan breaks around my calendar: take them before meetings, never during' ([bool]$script:S.CalendarOn); & $add $c.CalOn $null
    $calRow = & $rowOf 0 20
    $c.CalUrl = [System.Windows.Forms.TextBox]::new(); $c.CalUrl.Width = Px 400; $c.CalUrl.Text = [string]$script:S.CalendarUrl; $c.CalUrl.AccessibleName = 'Calendar link'
    $c.CalUrl.Margin = [System.Windows.Forms.Padding]::new(0, (Px 2), (Px 6), 0)
    $c.CalCheck = [System.Windows.Forms.Button]::new(); $c.CalCheck.Text = 'Check link'; $c.CalCheck.AutoSize = $true; $c.CalCheck.Margin = [System.Windows.Forms.Padding]::new(0)
    $calRow.Controls.AddRange(@($c.CalUrl, $c.CalCheck)); & $add $calRow $null
    $c.CalHint = [System.Windows.Forms.Label]::new(); $c.CalHint.AutoSize = $true; $c.CalHint.UseMnemonic = $false
    $c.CalHint.MaximumSize = [System.Drawing.Size]::new((Px 560), 0); $c.CalHint.ForeColor = [System.Drawing.SystemColors]::GrayText
    $c.CalHint.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, (Px 2))
    $c.CalHint.Text = $(if ($script:CalStatus) { $script:CalStatus } else { 'Paste your calendar''s private link. Google Calendar: Settings > your calendar > Integrate calendar > Secret address in iCal format. Outlook: Settings > Calendar > Shared calendars > Publish a calendar > ICS. The link only reads, and stays on this PC.' })
    & $add $c.CalHint $null
    $c.CalLead = & $num 5 30 $script:S.CalendarLead; & $add 'Take the break this long before a meeting' (& $unit $c.CalLead 'min') 20
    # checking a link happens in the background, so the window doesn't freeze while it loads
    $script:ShowCalResult = {
        param($r)
        $cc = $script:SetCtl
        $cc.CalHint.Text = $r.Text; $cc.CalCheck.Enabled = $true
        $cc.CalHint.ForeColor = $(if ($r.Ok) { Get-HintColor } else { Get-ErrorColor })
        if ($r.Ok) { $cc.CalOn.Checked = $true }
        Send-ScreenReaderNote $cc.CalHint $r.Text
    }
    $c.CalCheck.add_Click({
        $cc = $script:SetCtl
        $u = ConvertTo-CalendarUrl $cc.CalUrl.Text
        if (-not $u) { & $script:ShowCalResult @{ Ok = $false; Text = 'Use the private link that starts with https:// (or webcal://).' }; return }
        $cc.CalHint.Text = 'Checking the link...'; $cc.CalHint.ForeColor = Get-HintColor; $cc.CalCheck.Enabled = $false
        try { $script:CalCheckTask = Start-CalendarDownload $u }
        catch { & $script:ShowCalResult @{ Ok = $false; Text = "Couldn't read the calendar: " + $_.Exception.GetBaseException().Message }; return }
        if (-not $script:CalCheckTimer) {
            $script:CalCheckTimer = [System.Windows.Forms.Timer]::new(); $script:CalCheckTimer.Interval = 200
            $script:CalCheckTimer.add_Tick({
                $tk = $script:CalCheckTask
                if ($tk -and -not $tk.IsCompleted) { return }
                $script:CalCheckTimer.Stop(); $script:CalCheckTask = $null
                $cc = $script:SetCtl
                if (-not $tk -or -not $cc -or $cc.CalHint.IsDisposed) { return }   # (Settings was closed meanwhile)
                try { & $script:ShowCalResult (Read-CalendarResult $tk) } catch { Write-Log "calendar check: $_" }
            })
        }
        $script:CalCheckTimer.Start()
    })

    # ---- Habits: a daily goal and the little extras
    $t = & $newTab '&Habits'
    & $add (& $heading 'Every day' 0) $null
    $c.Goal = & $num 1 30 $script:S.DailyGoal; & $add 'Daily goal, shown in Your week' (& $unit $c.Goal 'breaks a day')
    $c.Water = & $chk 'Count glasses of water (a button on the break screen and in the tray menu)' ([bool]$script:S.WaterOn); & $add $c.Water $null
    $eod = & $rowOf 8
    $c.Eod = & $lead (& $chk 'Nudge me to wrap up, with a summary of my day, after' ([bool]$script:S.EndOfDayOn))
    $c.EodH = & $num 2 14 $script:S.EndOfDayHours; $c.EodH.AccessibleName = 'Hours at my desk before the nudge'
    $eod.Controls.AddRange(@($c.Eod, $c.EodH, (& $small 'hours at my desk' 4 0))); & $add $eod $null
    & $add (& $heading 'More reminders') $null
    $eye = & $rowOf 4
    $c.Eye = & $lead (& $chk 'Remind me to rest my eyes every' ([bool]$script:S.EyeBreaksOn))
    $c.EyeMin = & $num 10 60 $script:S.EyeMinutes; $c.EyeMin.AccessibleName = 'Minutes between eye rests'
    $eye.Controls.AddRange(@($c.Eye, $c.EyeMin, (& $small 'min, then look far away for 20 seconds' 4 0))); & $add $eye $null
    $desk = & $rowOf 8
    $c.Desk = & $lead (& $chk 'Standing desk: remind me to switch - sit' ([bool]$script:S.StandingDeskOn))
    $c.DeskSit = & $num 15 120 $script:S.DeskSitMinutes; $c.DeskSit.AccessibleName = 'Minutes sitting'
    $c.DeskStand = & $num 5 60 $script:S.DeskStandMinutes; $c.DeskStand.AccessibleName = 'Minutes standing'
    $desk.Controls.AddRange(@($c.Desk, $c.DeskSit, (& $small 'min, then stand' 4 6), $c.DeskStand, (& $small 'min' 4 0))); & $add $desk $null
    & $add (& $heading 'Keys, motion and quiet') $null
    # keyboard shortcuts: click a box and press the keys
    $c.HotKeys = & $chk 'Keyboard shortcuts that work in any app' ([bool]$script:S.HotKeysOn); $c.HotKeys.Margin = [System.Windows.Forms.Padding]::new(0, (Px 4), 0, 0); & $add $c.HotKeys $null
    $hkBox = {
        param([string]$val, [string]$what)
        $b = [System.Windows.Forms.TextBox]::new(); $b.Width = Px 140; $b.Text = $val; $b.ReadOnly = $true
        $b.BackColor = [System.Drawing.SystemColors]::Window; $b.ShortcutsEnabled = $false; $b.Margin = [System.Windows.Forms.Padding]::new(0, (Px 2), (Px 14), 0)
        $b.AccessibleName = "Shortcut for $what"; $b.AccessibleDescription = 'Press the keys you want. Backspace clears it.'
        $b.add_KeyDown({
            param($s, $e)
            $e.SuppressKeyPress = $true; $e.Handled = $true
            $k = $e.KeyCode
            if (-not $e.Modifiers -and $k -in [System.Windows.Forms.Keys]::Back, [System.Windows.Forms.Keys]::Delete) { $s.Text = '' }
            elseif ([string]$k -notin $script:HotKeyNotKeys) {
                $mods = 0; if ($e.Control) { $mods += 2 }; if ($e.Alt) { $mods += 1 }; if ($e.Shift) { $mods += 4 }
                $hk = ConvertFrom-HotKey (Format-HotKey $mods $k)
                if ($hk) { $s.Text = $hk.Text } else { $s.Text = Format-HotKey $mods $k }   # (shown, and explained below)
            }
            & $script:SyncHotKeys
        })
        $b
    }
    $hkRow = & $rowOf 2 20
    $c.HkBreak = & $hkBox ([string]$script:S.HotKeyBreak) 'a break now'
    $c.HkSnooze = & $hkBox ([string]$script:S.HotKeySnooze) 'snooze'
    $hkRow.Controls.AddRange(@((& $small 'A break now' 0 6), $c.HkBreak, (& $small 'Snooze' 0 6), $c.HkSnooze)); & $add $hkRow $null
    $c.HkNote = [System.Windows.Forms.Label]::new(); $c.HkNote.AutoSize = $true; $c.HkNote.UseMnemonic = $false
    $c.HkNote.MaximumSize = [System.Drawing.Size]::new((Px 560), 0); $c.HkNote.ForeColor = [System.Drawing.SystemColors]::GrayText
    $c.HkNote.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, (Px 2)); & $add $c.HkNote $null
    # says what the boxes will do: keys that type a letter on this keyboard, or that another app has, are explained
    $script:SyncHotKeys = {
        $cc = $script:SetCtl; if (-not $cc) { return }
        $on = $cc.HotKeys.Checked; $cc.HkBreak.Enabled = $on; $cc.HkSnooze.Enabled = $on
        $notes = @()
        if ($on) {
            foreach ($p in (Resolve-HotKeys @($cc.HkBreak.Text, $cc.HkSnooze.Text) -Try)) {
                if ($p.Note) { $notes += $p.Note }
                else { $notes += @($script:HotKeyPlan | Where-Object { $_.Taken -and $p.Use -and $_.Taken -eq $p.Use.Text -and $_.Id -eq $p.Id } | ForEach-Object { $_.Note }) }     # (another app has them)
            }
        }
        $cc.HkNote.Text = (@('Click a box, then press the keys you want. Backspace clears it.') + @($notes | ForEach-Object { "$_." })) -join "`n"
    }
    $c.HotKeys.add_CheckedChanged({ & $script:SyncHotKeys })
    $mText = 'Less motion: no drifting lights, particles, hopping or confetti'
    if ([string]$script:S.ReducedMotion -notin 'on', 'off') { $mText += $(if (Test-WindowsAnimOff) { ' (on, like Windows'' animation setting)' } else { ' (follows Windows'' animation setting)' }) }
    $c.Motion = & $chk $mText (Test-ReducedMotion); & $add $c.Motion $null
    $c.Dnd = & $chk 'Respect Windows'' Do not disturb: no tips, small notes or sounds while it''s on (breaks still come, quietly)' ([bool]$script:S.RespectDnd); & $add $c.Dnd $null
    # (habits-extra)

    # ---- Sounds & music
    $t = & $newTab 'S&ounds && music'
    $c.Sound = & $chk 'Play sounds' ([bool]$script:S.Sound); & $add $c.Sound $null
    $c.Sound.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 2))
    # countdown sound: pick one and hear it
    $tickRow = [System.Windows.Forms.FlowLayoutPanel]::new(); $tickRow.AutoSize = $true; $tickRow.WrapContents = $false; $tickRow.Anchor = 'Left'
    $tickRow.Margin = [System.Windows.Forms.Padding]::new(0)
    $c.Style = [System.Windows.Forms.ComboBox]::new(); $c.Style.DropDownStyle = 'DropDownList'; $c.Style.Width = Px 150
    foreach ($k in $script:TickStyles.Keys) { [void]$c.Style.Items.Add($script:TickStyles[$k]) }
    $c.Style.SelectedIndex = [Math]::Max(0, @($script:TickStyles.Keys).IndexOf([string]$script:S.TickStyle))
    $c.Prev = [System.Windows.Forms.Button]::new(); $c.Prev.Text = 'Preview'; $c.Prev.AutoSize = $true
    $c.Prev.Margin = [System.Windows.Forms.Padding]::new((Px 6), 0, 0, 0)
    $c.Prev.add_Click({
        $style = @($script:TickStyles.Keys)[$script:SetCtl.Style.SelectedIndex]
        $script:PreviewStyle = $style; $script:PreviewLeft = 4
        if (-not $script:PreviewTimer) {
            $script:PreviewTimer = [System.Windows.Forms.Timer]::new(); $script:PreviewTimer.Interval = 1000
            $script:PreviewTimer.add_Tick({
                $old = $script:S.Sound; $script:S.Sound = $true
                Play-Tick $script:PreviewStyle
                $script:S.Sound = $old
                $script:PreviewLeft--; if ($script:PreviewLeft -le 0) { $script:PreviewTimer.Stop() }
            })
        }
        $script:PreviewTimer.Stop(); $script:PreviewTimer.Start()
        $old = $script:S.Sound; $script:S.Sound = $true; Play-Tick $style; $script:S.Sound = $old; $script:PreviewLeft--
    })
    $tickRow.Controls.Add($c.Style); $tickRow.Controls.Add($c.Prev)
    & $add 'Countdown sound (during breaks)' $tickRow 20
    $c.Whole = & $chk 'Also count down the whole heads-up with this sound (not just the last 10 seconds)' ([bool]$script:S.TickWholeHeadsUp); & $add $c.Whole $null
    $c.Whole.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 6), 0, (Px 2))
    $c.Vol = [System.Windows.Forms.TrackBar]::new()
    $c.Vol.Minimum = 0; $c.Vol.Maximum = 100; $c.Vol.TickFrequency = 10; $c.Vol.SmallChange = 5; $c.Vol.LargeChange = 10
    $c.Vol.Value = [Math]::Max(0, [Math]::Min(100, [int]$script:S.Volume)); $c.Vol.Width = Px 170; $c.Vol.Anchor = 'Left'
    # let go of the slider, or press an arrow key, to hear the new volume
    $script:PreviewVolume = { param([int]$v) $old = $script:S.Volume; $script:S.Volume = $v; Play-Sfx 'ding'; $script:S.Volume = $old }
    $c.Vol.add_MouseUp({ param($s, $e) & $script:PreviewVolume $s.Value })
    $c.Vol.add_KeyUp({ param($s, $e) if ($e.KeyValue -ge 33 -and $e.KeyValue -le 40) { & $script:PreviewVolume $s.Value } })   # Page Up/Down, End, Home, arrows
    & $add 'Volume of Tinop sounds (music has its own)' $c.Vol 20
    $c.PauseM = & $chk 'Pause videos (YouTube and others) when a break starts - your music keeps playing' ([bool]$script:S.PauseMedia); & $add $c.PauseM $null
    $c.PauseM.Margin = [System.Windows.Forms.Padding]::new(0, (Px 14), 0, (Px 2))
    $c.PauseMusic = & $chk 'Pause music too' ([bool]$script:S.PauseMusicToo); & $add $c.PauseMusic $null
    $c.PauseMusic.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, (Px 2))
    $c.ResumeM = & $chk 'Play them again when the break ends' ([bool]$script:S.ResumeMedia); & $add $c.ResumeM $null
    $c.ResumeM.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, (Px 2))
    # focus music: a summary and a button that opens its own small window
    $mus = [System.Windows.Forms.FlowLayoutPanel]::new(); $mus.AutoSize = $true; $mus.WrapContents = $false; $mus.Anchor = 'Left'
    $mus.Margin = [System.Windows.Forms.Padding]::new(0, (Px 14), 0, (Px 2))
    $c.MusicBtn = [System.Windows.Forms.Button]::new(); $c.MusicBtn.Text = 'Focus music...'; $c.MusicBtn.AutoSize = $true
    $c.MusicBtn.Margin = [System.Windows.Forms.Padding]::new(0)
    $c.MusicSum = [System.Windows.Forms.Label]::new(); $c.MusicSum.Text = Get-MusicSummary; $c.MusicSum.AutoSize = $true; $c.MusicSum.UseMnemonic = $false
    $c.MusicSum.ForeColor = [System.Drawing.SystemColors]::GrayText; $c.MusicSum.Margin = [System.Windows.Forms.Padding]::new((Px 8), (Px 7), 0, 0)
    $mus.Controls.AddRange(@($c.MusicBtn, $c.MusicSum))
    $c.MusicBtn.add_Click({ param($s, $e) if (Show-MusicSettings $s.FindForm()) { $script:SetCtl.MusicSum.Text = Get-MusicSummary } })
    & $add $mus $null

    # every page the same size: big enough for the fullest one, but never taller than the screen (then it scrolls)

    $maxW = 0; $maxH = 0
    foreach ($tb in $tables) { $sz = $tb.GetPreferredSize([System.Drawing.Size]::new(10000, 10000)); $maxW = [Math]::Max($maxW, $sz.Width); $maxH = [Math]::Max($maxH, $sz.Height) }
    $pw = $maxW + (Px 28); $ph = $maxH + (Px 26)
    $room = (Get-NoteArea).Height - (Px 300)     # less the title bar, the tabs, the options under them and the buttons
    $scroll = $ph -gt $room
    if ($scroll) { $ph = [Math]::Max((Px 240), $room); $pw += [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth }
    $pagesHost.Size = [System.Drawing.Size]::new($pw, $ph)
    foreach ($pg in $pages) { $pg.Size = $pagesHost.Size; $pg.AutoScroll = $scroll }
    [void]$outer.Controls.Add($strip); [void]$outer.Controls.Add($pagesHost)
    # Settings.Tabs: which page is showing (also used to jump to a page with a problem on Save)
    $c.Tabs = [pscustomobject]@{ Names = @($radios | ForEach-Object { $_.Text.Replace('&&', '|').Replace('&', '').Replace('|', '&') }) }
    $c.Tabs | Add-Member ScriptProperty TabCount { $this.Names.Count }
    $c.Tabs | Add-Member ScriptProperty SelectedIndex { $script:SettingsTab } { param($v) & $script:ShowSettingsTab ([int]$v) }

    # below the pages: start with Windows, then Save / Cancel
    $startupOn = if ($FirstRun) { $true } else { Test-Path $StartupLnk }
    $c.Startup = & $chk 'Start Tinop automatically when Windows starts' $startupOn
    $c.Startup.Margin = [System.Windows.Forms.Padding]::new((Px 2), (Px 12), 0, 0)
    [void]$outer.Controls.Add($c.Startup)
    $updText = $(if (Test-UpdatesSetUp) { 'Check once a day whether a newer Tinop is out (only tells you; never installs by itself)' }
        else { 'Check once a day whether a newer Tinop is out (not set up in this copy of Tinop)' })
    $c.Updates = & $chk $updText ([bool]$script:S.UpdateCheck)
    $c.Updates.Enabled = Test-UpdatesSetUp
    $c.Updates.Margin = [System.Windows.Forms.Padding]::new((Px 2), (Px 4), 0, 0)
    [void]$outer.Controls.Add($c.Updates)
    $btns = [System.Windows.Forms.FlowLayoutPanel]::new(); $btns.AutoSize = $true; $btns.FlowDirection = 'RightToLeft'
    $btns.Dock = 'Fill'; $btns.Margin = [System.Windows.Forms.Padding]::new(0, (Px 10), 0, 0)
    $ok = [System.Windows.Forms.Button]::new(); $ok.Text = 'Sa&ve'; $ok.AutoSize = $true; $ok.Tag = 'primary'
    $ok.Padding = [System.Windows.Forms.Padding]::new((Px 10), (Px 2), (Px 10), (Px 2))
    $cancel = [System.Windows.Forms.Button]::new(); $cancel.Text = 'Cancel'; $cancel.AutoSize = $true
    $cancel.Padding = [System.Windows.Forms.Padding]::new((Px 6), (Px 2), (Px 6), (Px 2))
    $cancel.DialogResult = 'Cancel'
    $btns.Controls.Add($ok); $btns.Controls.Add($cancel)
    # what stops Save, said next to the buttons, in the room that is left there; it goes as soon as you change it
    $c.Problem = [System.Windows.Forms.Label]::new(); $c.Problem.AutoSize = $true; $c.Problem.UseMnemonic = $false; $c.Problem.ForeColor = Get-ErrorColor
    $c.Problem.Anchor = 'None'; $c.Problem.Margin = [System.Windows.Forms.Padding]::new((Px 2), 0, (Px 12), 0); $btns.Font = $f.Font
    $w = $pw - $ok.GetPreferredSize([System.Drawing.Size]::Empty).Width - $cancel.GetPreferredSize([System.Drawing.Size]::Empty).Width - (Px 28)
    $c.Problem.MinimumSize = [System.Drawing.Size]::new($w, 0); $c.Problem.MaximumSize = [System.Drawing.Size]::new($w, 0)
    $btns.Controls.Add($c.Problem)
    [void]$outer.Controls.Add($btns)
    $f.AcceptButton = $ok; $f.CancelButton = $cancel
    $f.Controls.Add($outer)
    $script:SetCtl = $c

    # options that only matter when the one above them is on are greyed out while it's off
    $script:SyncSettings = {
        $cc = $script:SetCtl; if (-not $cc) { return }
        $snd = $cc.Sound.Checked; $tick = @($script:TickStyles.Keys)[[Math]::Max(0, $cc.Style.SelectedIndex)] -ne 'none'
        foreach ($pair in @(
                @($cc.LongOn.Checked, @($cc.LongEvery, $cc.LongMin)),
                @($cc.Hours.Checked, @($cc.Start, $cc.End)),
                @($cc.CalOn.Checked, @($cc.CalLead)),
                @($cc.Eod.Checked, @($cc.EodH)),
                @($cc.Eye.Checked, @($cc.EyeMin)),
                @($cc.Desk.Checked, @($cc.DeskSit, $cc.DeskStand)),
                @($cc.PauseM.Checked, @($cc.PauseMusic, $cc.ResumeM)),
                @($snd, @($cc.Style, $cc.Prev, $cc.Vol)),
                @(($snd -and $tick), @($cc.Whole)))) {
            foreach ($x in $pair[1]) { if ($x.Enabled -ne [bool]$pair[0]) { $x.Enabled = [bool]$pair[0] } }
        }
    }
    foreach ($x in @($c.LongOn, $c.Hours, $c.CalOn, $c.Eod, $c.Eye, $c.Desk, $c.PauseM, $c.Sound)) { $x.add_CheckedChanged({ & $script:SyncSettings }) }
    $c.Style.add_SelectedIndexChanged({ & $script:SyncSettings })
    & $script:SyncSettings
    $changed = { $script:SetCtl.Problem.Text = '' }
    foreach ($x in @($c.Hours, $c.CalOn)) { $x.add_CheckedChanged($changed) }
    foreach ($x in @($c.Start, $c.End)) { $x.add_SelectedIndexChanged($changed) }
    $c.CalUrl.add_TextChanged($changed)
    & $script:SyncHotKeys
    Set-SettingsLook $f
    # reopen where you left off (the welcome screen always starts on Schedule)
    & $script:ShowSettingsTab $(if (-not $FirstRun -and $script:SettingsTab -ge 0 -and $script:SettingsTab -lt $pages.Count) { $script:SettingsTab } else { 0 })
    $c.CalHint.ForeColor = $(if ($script:CalStatusBad) { Get-ErrorColor } else { Get-HintColor })
    $ok.add_Click({
        param($s, $e)
        $cc = $script:SetCtl
        $page = 0; $at = $cc.Start; $p = Get-HoursProblem $cc.Hours.Checked $cc.Start.Text $cc.End.Text
        if (-not $p) { $page = 1; $at = $cc.CalUrl; $p = Get-CalendarProblem $cc.CalOn.Checked $cc.CalUrl.Text }
        $cc.Problem.Text = $p
        if ($p) { & $script:ShowSettingsTab $page; [void]$at.Focus(); Send-ScreenReaderNote $cc.Problem $p; return }
        $s.FindForm().DialogResult = [System.Windows.Forms.DialogResult]::OK
    })
    $f.add_Shown({ param($s, $e) $s.Activate() })    # comes to the front, without staying on top of everything

    if ($NoShow) { $script:LastSettingsForm = $f; return }
    $script:SettingsOpen = $true
    try { $r = $f.ShowDialog() } finally { $script:SettingsOpen = $false }

    if ($r -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:S.IntervalMinutes   = [int]$c.Interval.Value
        $script:S.BreakMinutes      = [int]$c.Break.Value
        $script:S.LongBreakOn       = [bool]$c.LongOn.Checked
        $script:S.LongBreakEvery    = [int]$c.LongEvery.Value
        $script:S.LongBreakMinutes  = [int]$c.LongMin.Value
        $script:S.WarnSeconds       = [int]$c.Warn.Value
        $script:S.SnoozeMinutes     = [int]$c.Snooze.Value
        $script:S.MaxSnoozes        = [int]$c.MaxSn.Value
        $script:S.IdleResetMinutes  = [int]$c.Idle.Value
        $script:S.AwayOnlyCountdown = [bool]$c.Away.Checked
        $script:S.HoldWhenBusy      = [bool]$c.Busy.Checked
        $script:S.NaturalPause      = [bool]$c.Natural.Checked
        $script:S.BreakAllScreens   = [bool]$c.AllScr.Checked
        $script:S.RespectDnd        = [bool]$c.Dnd.Checked
        $script:S.DailyGoal         = [int]$c.Goal.Value
        $script:S.WaterOn           = [bool]$c.Water.Checked
        $script:S.EndOfDayOn        = [bool]$c.Eod.Checked
        $script:S.EndOfDayHours     = [int]$c.EodH.Value
        $hkWas = '{0}|{1}|{2}' -f $script:S.HotKeysOn, $script:S.HotKeyBreak, $script:S.HotKeySnooze
        $script:S.HotKeysOn = [bool]$c.HotKeys.Checked; $script:S.HotKeyBreak = $c.HkBreak.Text.Trim(); $script:S.HotKeySnooze = $c.HkSnooze.Text.Trim()
        if ($hkWas -ne ('{0}|{1}|{2}' -f $script:S.HotKeysOn, $script:S.HotKeyBreak, $script:S.HotKeySnooze)) { Start-HotKeys }
        $wantStill = [bool]$c.Motion.Checked                     # left as Windows has it: keep following Windows
        if ([string]$script:S.ReducedMotion -notin 'on', 'off' -and $wantStill -eq (Test-WindowsAnimOff)) { $script:S.ReducedMotion = 'auto' }
        else { $script:S.ReducedMotion = $(if ($wantStill) { 'on' } else { 'off' }) }
        $script:S.EyeBreaksOn       = [bool]$c.Eye.Checked
        $script:S.EyeMinutes        = [int]$c.EyeMin.Value
        if ([bool]$c.Desk.Checked -and -not $script:S.StandingDeskOn) { $script:Posture = 'sit'; $script:PostureSec = 0.0 }   # starts sitting
        $script:S.StandingDeskOn    = [bool]$c.Desk.Checked
        $script:S.DeskSitMinutes    = [int]$c.DeskSit.Value
        $script:S.DeskStandMinutes  = [int]$c.DeskStand.Value
        # (habits-save)
        $calChanged = ([string]$script:S.CalendarUrl) -ne $c.CalUrl.Text.Trim() -or [bool]$script:S.CalendarOn -ne [bool]$c.CalOn.Checked
        $script:S.CalendarOn        = [bool]$c.CalOn.Checked
        $script:S.CalendarUrl       = $c.CalUrl.Text.Trim()
        $script:S.CalendarLead      = [int]$c.CalLead.Value
        if ($calChanged) { $script:CalFetchedAt = [DateTime]::MinValue; Start-CalendarFetch }   # read the new link straight away
        $script:S.UpdateCheck       = [bool]$c.Updates.Checked
        $script:S.Sound             = [bool]$c.Sound.Checked
        $script:S.TickStyle         = @($script:TickStyles.Keys)[[Math]::Max(0, $c.Style.SelectedIndex)]
        $script:S.TickSound         = $script:S.TickStyle -ne 'none'
        $script:S.TickWholeHeadsUp  = [bool]$c.Whole.Checked
        $script:S.TipsOn            = [bool]$c.Tips.Checked
        $script:S.PauseMedia        = [bool]$c.PauseM.Checked
        $script:S.PauseMusicToo     = [bool]$c.PauseMusic.Checked
        $script:S.ResumeMedia       = [bool]$c.ResumeM.Checked
        $script:S.Volume            = [int]$c.Vol.Value
        $script:S.ActiveHoursOn     = [bool]$c.Hours.Checked
        $script:S.ActiveStart       = $c.Start.Text.Trim()
        $script:S.ActiveEnd         = $c.End.Text.Trim()
        Save-Settings
        Set-Startup ([bool]$c.Startup.Checked)
        Update-CycleTarget
        Update-Tray
    } elseif ($FirstRun) {
        Save-Settings   # keep the defaults so the welcome screen doesn't show every time
    }
    $f.Dispose()
}

function Set-Startup([bool]$on) {
    try {
        $oldLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'StandUp Buddy.lnk'   # from before the rename
        if (Test-Path $oldLnk) { Remove-Item -Path $oldLnk -Force }
        if ($on) {
            $sh = New-Object -ComObject WScript.Shell
            $l = $sh.CreateShortcut($StartupLnk)
            $l.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
            $l.Arguments = '"' + $Launcher + '"'
            $l.WorkingDirectory = $ScriptDir
            $l.Description = 'Tinop - stand-up reminders'
            $ico = Join-Path $ScriptDir 'Tinop.ico'
            if (Test-Path $ico) { $l.IconLocation = $ico + ',0' }
            $l.Save()
        } elseif (Test-Path $StartupLnk) {
            Remove-Item -Path $StartupLnk -Force
        }
    } catch { Write-Log "startup: $_" }
}
