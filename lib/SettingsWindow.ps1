# Tinop - SettingsWindow.ps1
# The Settings window (three tabs), the Focus music window, and the routine name box.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.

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
    $ok = [System.Windows.Forms.Button]::new(); $ok.Text = 'Save'; $ok.AutoSize = $true; $ok.DialogResult = 'OK'
    $no = [System.Windows.Forms.Button]::new(); $no.Text = 'Cancel'; $no.AutoSize = $true; $no.DialogResult = 'Cancel'
    $bp.Controls.AddRange(@($ok, $no))
    $p.Controls.AddRange(@($l, $tb, $bp)); $p.Location = [System.Drawing.Point]::new((Px 14), (Px 12)); $d.Controls.Add($p)
    $d.AcceptButton = $ok; $d.CancelButton = $no
    $r = $d.ShowDialog($owner); $name = $tb.Text; $d.Dispose()
    if ($r -eq [System.Windows.Forms.DialogResult]::OK -and $name.Trim()) { return $name.Trim() }
}

# The "Focus music" window: what to play and when. Returns $true when you saved.
function Show-MusicSettings($owner, [switch]$NoShow) {
    $f = [System.Windows.Forms.Form]::new()
    $f.Text = 'Tinop - Focus music'
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.ShowInTaskbar = $false
    $f.StartPosition = $(if ($owner) { 'CenterParent' } else { 'CenterScreen' }); $f.TopMost = $true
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
    $m.On = [System.Windows.Forms.CheckBox]::new(); $m.On.Text = 'Play my focus music when a focus session starts'; $m.On.AutoSize = $true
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
    $m.Local = [System.Windows.Forms.TextBox]::new(); $m.Local.Width = Px 290; $m.Local.Margin = [System.Windows.Forms.Padding]::new(0, (Px 2), (Px 6), 0)
    if ($kind -eq 'local') { $m.Local.Text = [string]$script:S.FocusMusic }
    $m.Folder = [System.Windows.Forms.Button]::new(); $m.Folder.Text = 'Folder...'; $m.Folder.AutoSize = $true; $m.Folder.Margin = [System.Windows.Forms.Padding]::new(0)
    $m.File = [System.Windows.Forms.Button]::new(); $m.File.Text = 'File...'; $m.File.AutoSize = $true; $m.File.Margin = [System.Windows.Forms.Padding]::new((Px 4), 0, 0, 0)
    $m.LocalRow.Controls.AddRange(@($m.Local, $m.Folder, $m.File))
    $b.Controls.Add($m.LocalRow)
    $b.Controls.Add((& $indent (& $hint 'A folder (shuffled, subfolders too), a song or a playlist file. Tinop plays it itself.') 2 0))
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
    $m.Link = [System.Windows.Forms.TextBox]::new(); $m.Link.Width = Px 420; [void](& $indent $m.Link 2 0)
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
    $m.When = [System.Windows.Forms.ComboBox]::new(); $m.When.DropDownStyle = 'DropDownList'; $m.When.Width = Px 330
    foreach ($k in $script:MusicWhen.Keys) { [void]$m.When.Items.Add($script:MusicWhen[$k]) }
    $m.When.SelectedIndex = [Math]::Max(0, @($script:MusicWhen.Keys).IndexOf([string]$script:S.FocusMusicWhen))
    $b.Controls.Add($m.When)
    $b.Controls.Add((& $hint 'Starting work: Tinop starting, turning back on, or you coming back after being away. Music that is already playing is left alone.'))
    $t.Controls.Add($b)

    $btns = [System.Windows.Forms.FlowLayoutPanel]::new(); $btns.AutoSize = $true; $btns.WrapContents = $false; $btns.Dock = 'Fill'
    $btns.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), 0, 0)
    $m.Try = [System.Windows.Forms.Button]::new(); $m.Try.Text = 'Try it now'; $m.Try.AutoSize = $true; $m.Try.Margin = [System.Windows.Forms.Padding]::new(0, 0, (Px 60), 0)
    $ok = [System.Windows.Forms.Button]::new(); $ok.Text = 'Save'; $ok.AutoSize = $true
    $cancel = [System.Windows.Forms.Button]::new(); $cancel.Text = 'Cancel'; $cancel.AutoSize = $true; $cancel.DialogResult = 'Cancel'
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
        $mc.LinkHint.Text = Get-MusicLinkHint $mc.Link.Text
        $both = -not $mc.KLast.Checked
        $mc.StartHead.Visible = $both; $mc.StartBox.Visible = $both
    }
    $script:SyncMusic = $sync
    & $sync
    foreach ($c in @($m.On, $m.KLocal, $m.KLink, $m.KLast)) { $c.add_CheckedChanged({ & $script:SyncMusic }) }
    $m.Link.add_TextChanged({ & $script:SyncMusic })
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
            elseif ($mc.KLink.Checked -and -not $target) { 'Paste a playlist link, or choose another option.' })
        if ($problem) { [void][System.Windows.Forms.MessageBox]::Show($s.FindForm(), $problem, 'Tinop'); return }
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

function Show-Settings([switch]$FirstRun, [switch]$NoShow) {
    if ($script:SettingsOpen) { return }
    $f = [System.Windows.Forms.Form]::new()
    $f.Text = "Tinop $TinopVersion - Settings"
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'; $f.TopMost = $true
    if ($script:IconGreen) { $f.Icon = $script:IconGreen }
    $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
    $f.Font = Fnt 10
    $f.Padding = [System.Windows.Forms.Padding]::new((Px 16))

    # Layout: (a welcome line on first run), then three tabs - Schedule, Breaks, Sounds & music -
    # then "start with Windows" and the Save / Cancel buttons. $add puts a row into the current tab ($t).
    $outer = [System.Windows.Forms.TableLayoutPanel]::new()
    $outer.AutoSize = $true; $outer.AutoSizeMode = 'GrowAndShrink'; $outer.ColumnCount = 1; $outer.Dock = 'Fill'
    $tabs = [System.Windows.Forms.TabControl]::new()
    $tabs.Font = $f.Font      # set now, so the tabs are measured in the font they'll be shown in
    $tabs.Padding = [System.Drawing.Point]::new((Px 14), (Px 5))     # roomier tab headers
    $tabs.Margin = [System.Windows.Forms.Padding]::new(0)
    $tables = [System.Collections.ArrayList]::new()
    $newTab = {
        param([string]$title)
        $pg = [System.Windows.Forms.TabPage]::new($title)
        $pg.UseVisualStyleBackColor = $false; $pg.BackColor = [System.Drawing.SystemColors]::Window   # plain, so the volume slider blends in
        $tb = [System.Windows.Forms.TableLayoutPanel]::new()
        # not docked, so it can be measured at its natural size (see "every tab the same size" below)
        $tb.AutoSize = $true; $tb.AutoSizeMode = 'GrowAndShrink'; $tb.ColumnCount = 2
        $tb.Location = [System.Drawing.Point]::new((Px 14), (Px 12))
        $tb.BackColor = [System.Drawing.Color]::Transparent
        $pg.Controls.Add($tb); [void]$tabs.TabPages.Add($pg); [void]$tables.Add($tb)
        $script:SetRow = 0
        $tb
    }
    $add = {
        param($left, $right)
        if ($left -is [string]) {
            $lbl = [System.Windows.Forms.Label]::new(); $lbl.Text = $left; $lbl.AutoSize = $true
            $lbl.Anchor = 'Left'; $lbl.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), (Px 12), (Px 6))
            $t.Controls.Add($lbl, 0, $script:SetRow)
            $t.Controls.Add($right, 1, $script:SetRow)
        } else {
            $t.Controls.Add($left, 0, $script:SetRow)
            $t.SetColumnSpan($left, 2)
        }
        $script:SetRow++
    }
    $num = {
        param([int]$min, [int]$max, $val)
        $n = [System.Windows.Forms.NumericUpDown]::new()
        $n.Minimum = $min; $n.Maximum = $max; $n.Value = [Math]::Min($max, [Math]::Max($min, [int]$val))
        $n.Width = Px 80; $n.Anchor = 'Left'
        $n
    }
    $chk = {
        param([string]$text, [bool]$val)
        $c = [System.Windows.Forms.CheckBox]::new(); $c.Text = $text; $c.Checked = $val; $c.AutoSize = $true
        $c.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), 0, (Px 2))
        $c
    }

    if ($FirstRun) {
        $hello = [System.Windows.Forms.Label]::new()
        $hello.Text = "Welcome! I'll remind you to stand up and move. Pick a schedule that works for you - you can change it any time by right-clicking the T icon near the clock."
        $hello.AutoSize = $true; $hello.MaximumSize = [System.Drawing.Size]::new((Px 460), 0)
        $hello.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 12))
        [void]$outer.Controls.Add($hello)
    }
    $c = @{}
    $t = & $newTab 'Schedule'
    # routine: a ready-made rhythm that fills in the schedule below, or Custom
    $c.Routine = [System.Windows.Forms.ComboBox]::new(); $c.Routine.DropDownStyle = 'DropDownList'; $c.Routine.Width = Px 190
    $c.Routine.MaxDropDownItems = 20
    & $add 'Routine' $c.Routine
    $c.About = [System.Windows.Forms.Label]::new(); $c.About.AutoSize = $true; $c.About.MaximumSize = [System.Drawing.Size]::new((Px 560), 0)
    $c.About.ForeColor = [System.Drawing.SystemColors]::GrayText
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
    $c.Interval = & $num 10 180 $script:S.IntervalMinutes;  & $add 'Remind me to stand every (minutes)' $c.Interval
    $c.Break    = & $num 1 15 $script:S.BreakMinutes;       & $add 'Break length (minutes)' $c.Break
    # every few stand-ups, a longer break
    $lb = [System.Windows.Forms.FlowLayoutPanel]::new(); $lb.AutoSize = $true; $lb.WrapContents = $false
    $lb.Margin = [System.Windows.Forms.Padding]::new(0, (Px 4), 0, (Px 2))
    $c.LongOn = & $chk 'Every' ([bool]$script:S.LongBreakOn); $c.LongOn.Margin = [System.Windows.Forms.Padding]::new(0, (Px 3), (Px 4), 0)
    $c.LongEvery = & $num 2 12 $script:S.LongBreakEvery; $c.LongEvery.Width = Px 52
    $lbl1 = [System.Windows.Forms.Label]::new(); $lbl1.Text = 'stand-ups, take a longer break of'; $lbl1.AutoSize = $true
    $lbl1.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 6), (Px 4), 0)
    $c.LongMin = & $num 3 60 $script:S.LongBreakMinutes; $c.LongMin.Width = Px 52
    $lbl2 = [System.Windows.Forms.Label]::new(); $lbl2.Text = 'minutes'; $lbl2.AutoSize = $true
    $lbl2.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 6), 0, 0)
    $lb.Controls.AddRange(@($c.LongOn, $c.LongEvery, $lbl1, $c.LongMin, $lbl2))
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
            $q = [System.Windows.Forms.MessageBox]::Show($s.FindForm(), "You already have a routine called '$($name.Trim())'. Replace it?", 'Tinop', 'YesNo', 'Question')
            if ($q -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        }
        $err = Save-MyRoutine $name $cc.Interval.Value $cc.Break.Value $cc.LongOn.Checked $cc.LongEvery.Value $cc.LongMin.Value
        if ($err) { [void][System.Windows.Forms.MessageBox]::Show($s.FindForm(), $err, 'Tinop'); return }
        & $script:ShowRoutine $cc
    })
    $c.DelRoutine.add_Click({
        param($s, $e)
        $cc = $script:SetCtl; $i = $cc.Routine.SelectedIndex
        if ($i -lt 0 -or $i -ge $script:RoutineKeys.Count -or $script:RoutineKeys[$i] -notlike 'my:*') { return }
        $name = $script:RoutineKeys[$i].Substring(3)
        $q = [System.Windows.Forms.MessageBox]::Show($s.FindForm(), "Delete your routine '$name'? Your current numbers stay as they are.", 'Tinop', 'YesNo', 'Question', 'Button2')
        if ($q -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        Remove-MyRoutine $name
        & $script:ShowRoutine $cc
    })
    $onNumbers = { if (-not $script:RoutineSync) { & $script:ShowRoutine $script:SetCtl } }
    foreach ($n in @($c.Interval, $c.Break, $c.LongEvery, $c.LongMin)) { $n.add_ValueChanged($onNumbers) }
    $c.LongOn.add_CheckedChanged($onNumbers)
    $c.Warn     = & $num 0 300 $script:S.WarnSeconds;       & $add 'Heads-up before a break (seconds, 0 = off)' $c.Warn
    # active hours
    $hrs = [System.Windows.Forms.FlowLayoutPanel]::new(); $hrs.AutoSize = $true; $hrs.WrapContents = $false
    $hrs.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, 0)
    $c.Hours = & $chk 'Only remind me between' ([bool]$script:S.ActiveHoursOn)
    $c.Start = [System.Windows.Forms.TextBox]::new(); $c.Start.Text = [string]$script:S.ActiveStart; $c.Start.Width = Px 60
    $and = [System.Windows.Forms.Label]::new(); $and.Text = 'and'; $and.AutoSize = $true; $and.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 6), (Px 4), 0)
    $c.End = [System.Windows.Forms.TextBox]::new(); $c.End.Text = [string]$script:S.ActiveEnd; $c.End.Width = Px 60
    $c.Hours.Margin = [System.Windows.Forms.Padding]::new(0, (Px 3), (Px 6), 0)
    $hrs.Controls.AddRange(@($c.Hours, $c.Start, $and, $c.End))
    & $add $hrs $null

    # ---- Breaks: snoozing, being away, calls, tips
    $t = & $newTab 'Breaks'
    $c.Snooze   = & $num 1 30 $script:S.SnoozeMinutes;      & $add 'Snooze length (minutes)' $c.Snooze
    $c.MaxSn    = & $num 0 5 $script:S.MaxSnoozes;          & $add 'Snoozes allowed before each break' $c.MaxSn
    $c.Idle     = & $num 1 30 $script:S.IdleResetMinutes;   & $add 'Away from the PC this long counts as a break (minutes)' $c.Idle
    $c.Away  = & $chk 'Pause the break timer while I work in another app' ([bool]$script:S.AwayOnlyCountdown); & $add $c.Away $null
    $c.Busy  = & $chk 'Wait while I am on a call or using a full-screen app (presentations, games, videos)' ([bool]$script:S.HoldWhenBusy); & $add $c.Busy $null
    $c.AllScr = & $chk 'Show the full break screen on every monitor (off: the other monitors are just dimmed)' ([bool]$script:S.BreakAllScreens); & $add $c.AllScr $null
    $c.Natural = & $chk 'Start breaks at a natural pause - when I stop typing or switch apps - up to 3 minutes early' ([bool]$script:S.NaturalPause); & $add $c.Natural $null
    $c.Tips = & $chk 'Show a health tip halfway between breaks' ([bool]$script:S.TipsOn); & $add $c.Tips $null
    # calendar: take breaks before meetings, never during them
    $c.CalOn = & $chk 'Plan breaks around my calendar: take them before meetings, never during' ([bool]$script:S.CalendarOn)
    $c.CalOn.Margin = [System.Windows.Forms.Padding]::new(0, (Px 14), 0, (Px 2)); & $add $c.CalOn $null
    $calRow = [System.Windows.Forms.FlowLayoutPanel]::new(); $calRow.AutoSize = $true; $calRow.WrapContents = $false; $calRow.Margin = [System.Windows.Forms.Padding]::new((Px 20), 0, 0, 0)
    $c.CalUrl = [System.Windows.Forms.TextBox]::new(); $c.CalUrl.Width = Px 400; $c.CalUrl.Text = [string]$script:S.CalendarUrl
    $c.CalUrl.Margin = [System.Windows.Forms.Padding]::new(0, (Px 2), (Px 6), 0)
    $c.CalCheck = [System.Windows.Forms.Button]::new(); $c.CalCheck.Text = 'Check link'; $c.CalCheck.AutoSize = $true; $c.CalCheck.Margin = [System.Windows.Forms.Padding]::new(0)
    $calRow.Controls.AddRange(@($c.CalUrl, $c.CalCheck)); & $add $calRow $null
    $c.CalHint = [System.Windows.Forms.Label]::new(); $c.CalHint.AutoSize = $true; $c.CalHint.UseMnemonic = $false
    $c.CalHint.MaximumSize = [System.Drawing.Size]::new((Px 560), 0); $c.CalHint.ForeColor = [System.Drawing.SystemColors]::GrayText
    $c.CalHint.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, (Px 2))
    $c.CalHint.Text = $(if ($script:CalStatus) { $script:CalStatus } else { 'Paste your calendar''s private link. Google Calendar: Settings > your calendar > Integrate calendar > Secret address in iCal format. Outlook: Settings > Calendar > Shared calendars > Publish a calendar > ICS. The link only reads, and stays on this PC.' })
    & $add $c.CalHint $null
    $c.CalLead = & $num 5 30 $script:S.CalendarLead; & $add 'Take the break this many minutes before a meeting' $c.CalLead
    $c.CalCheck.add_Click({
        param($s, $e)
        $cc = $script:SetCtl; $cc.CalHint.Text = 'Checking...'; $cc.CalHint.Refresh()
        $r = Test-CalendarLink $cc.CalUrl.Text
        $cc.CalHint.Text = $r.Text
        $cc.CalHint.ForeColor = $(if ($r.Ok) { [System.Drawing.SystemColors]::GrayText } else { [System.Drawing.Color]::FromArgb(194, 54, 31) })
        if ($r.Ok) { $cc.CalOn.Checked = $true }
    })

    # ---- Habits: a daily goal and the little extras
    $t = & $newTab 'Habits'
    $c.Goal = & $num 1 30 $script:S.DailyGoal; & $add 'Daily goal (breaks a day, shown in Your week)' $c.Goal
    $c.Water = & $chk 'Count glasses of water (a button on the break screen and in the tray menu)' ([bool]$script:S.WaterOn); & $add $c.Water $null
    $eod = [System.Windows.Forms.FlowLayoutPanel]::new(); $eod.AutoSize = $true; $eod.WrapContents = $false; $eod.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, 0)
    $c.Eod = & $chk 'Nudge me to wrap up, with a summary of my day, after' ([bool]$script:S.EndOfDayOn); $c.Eod.Margin = [System.Windows.Forms.Padding]::new(0, (Px 3), (Px 6), 0)
    $c.EodH = & $num 2 14 $script:S.EndOfDayHours
    $eodL = [System.Windows.Forms.Label]::new(); $eodL.Text = 'hours at my desk'; $eodL.AutoSize = $true; $eodL.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 6), 0, 0)
    $eod.Controls.AddRange(@($c.Eod, $c.EodH, $eodL)); & $add $eod $null
    # keyboard shortcuts: click a box and press the keys
    $c.HotKeys = & $chk 'Keyboard shortcuts that work in any app' ([bool]$script:S.HotKeysOn); $c.HotKeys.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, 0); & $add $c.HotKeys $null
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
    $hkRow = [System.Windows.Forms.FlowLayoutPanel]::new(); $hkRow.AutoSize = $true; $hkRow.WrapContents = $false; $hkRow.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, 0)
    $hkL1 = [System.Windows.Forms.Label]::new(); $hkL1.Text = 'A break now'; $hkL1.AutoSize = $true; $hkL1.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), (Px 6), 0)
    $c.HkBreak = & $hkBox ([string]$script:S.HotKeyBreak) 'a break now'
    $hkL2 = [System.Windows.Forms.Label]::new(); $hkL2.Text = 'Snooze'; $hkL2.AutoSize = $true; $hkL2.Margin = [System.Windows.Forms.Padding]::new(0, (Px 6), (Px 6), 0)
    $c.HkSnooze = & $hkBox ([string]$script:S.HotKeySnooze) 'snooze'
    $hkRow.Controls.AddRange(@($hkL1, $c.HkBreak, $hkL2, $c.HkSnooze)); & $add $hkRow $null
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
                elseif ($p.Use -and $script:HotKeyFails -contains $p.Use.Text) { $notes += "$($p.Use.Text) is already used by another app. Pick other keys for $($p.What)" }
            }
        }
        $cc.HkNote.Text = (@('Click a box, then press the keys you want. Backspace clears it.') + $notes) -join "`n"
    }
    $c.HotKeys.add_CheckedChanged({ & $script:SyncHotKeys })
    $mText = 'Less motion: no drifting lights, particles, hopping or confetti'
    if ([string]$script:S.ReducedMotion -notin 'on', 'off') { $mText += $(if (Test-WindowsAnimOff) { ' (on, like Windows'' animation setting)' } else { ' (follows Windows'' animation setting)' }) }
    $c.Motion = & $chk $mText (Test-ReducedMotion); & $add $c.Motion $null
    $eye = [System.Windows.Forms.FlowLayoutPanel]::new(); $eye.AutoSize = $true; $eye.WrapContents = $false; $eye.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, 0)
    $c.Eye = & $chk 'Remind me to rest my eyes every' ([bool]$script:S.EyeBreaksOn); $c.Eye.Margin = [System.Windows.Forms.Padding]::new(0, (Px 3), (Px 6), 0)
    $c.EyeMin = & $num 10 60 $script:S.EyeMinutes
    $eyeL = [System.Windows.Forms.Label]::new(); $eyeL.Text = 'minutes (20 seconds looking far away)'; $eyeL.AutoSize = $true; $eyeL.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 6), 0, 0)
    $eye.Controls.AddRange(@($c.Eye, $c.EyeMin, $eyeL)); & $add $eye $null
    $desk = [System.Windows.Forms.FlowLayoutPanel]::new(); $desk.AutoSize = $true; $desk.WrapContents = $false; $desk.Margin = [System.Windows.Forms.Padding]::new(0, (Px 8), 0, 0)
    $c.Desk = & $chk 'Standing desk: remind me to switch - sit' ([bool]$script:S.StandingDeskOn); $c.Desk.Margin = [System.Windows.Forms.Padding]::new(0, (Px 3), (Px 6), 0)
    $c.DeskSit = & $num 15 120 $script:S.DeskSitMinutes
    $deskL = [System.Windows.Forms.Label]::new(); $deskL.Text = 'min, then stand'; $deskL.AutoSize = $true; $deskL.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 6), (Px 6), 0)
    $c.DeskStand = & $num 5 60 $script:S.DeskStandMinutes
    $deskL2 = [System.Windows.Forms.Label]::new(); $deskL2.Text = 'min'; $deskL2.AutoSize = $true; $deskL2.Margin = [System.Windows.Forms.Padding]::new((Px 4), (Px 6), 0, 0)
    $desk.Controls.AddRange(@($c.Desk, $c.DeskSit, $deskL, $c.DeskStand, $deskL2)); & $add $desk $null
    $c.Dnd = & $chk 'Respect Windows'' Do not disturb: no tips, small notes or sounds while it''s on (breaks still come, quietly)' ([bool]$script:S.RespectDnd); & $add $c.Dnd $null
    # (habits-extra)

    # ---- Sounds & music
    $t = & $newTab 'Sounds & music'
    $c.Sound = & $chk 'Play sounds' ([bool]$script:S.Sound); & $add $c.Sound $null
    $c.Sound.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, (Px 2))
    # countdown sound: pick one and hear it
    $tickRow = [System.Windows.Forms.FlowLayoutPanel]::new(); $tickRow.AutoSize = $true; $tickRow.WrapContents = $false; $tickRow.Anchor = 'Left'
    $tickRow.Margin = [System.Windows.Forms.Padding]::new(0)
    $c.Style = [System.Windows.Forms.ComboBox]::new(); $c.Style.DropDownStyle = 'DropDownList'; $c.Style.Width = Px 150
    foreach ($k in $script:TickStyles.Keys) { [void]$c.Style.Items.Add($script:TickStyles[$k]) }
    $c.Style.SelectedIndex = [Math]::Max(0, @($script:TickStyles.Keys).IndexOf([string]$script:S.TickStyle))
    $prev = [System.Windows.Forms.Button]::new(); $prev.Text = 'Preview'; $prev.AutoSize = $true
    $prev.Margin = [System.Windows.Forms.Padding]::new((Px 6), 0, 0, 0)
    $prev.add_Click({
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
    $tickRow.Controls.Add($c.Style); $tickRow.Controls.Add($prev)
    & $add 'Countdown sound (during breaks)' $tickRow
    $c.Whole = & $chk 'Also count down the whole heads-up with this sound (not just the last 10 seconds)' ([bool]$script:S.TickWholeHeadsUp); & $add $c.Whole $null
    $c.Vol = [System.Windows.Forms.TrackBar]::new()
    $c.Vol.Minimum = 0; $c.Vol.Maximum = 100; $c.Vol.TickFrequency = 10; $c.Vol.SmallChange = 5; $c.Vol.LargeChange = 10
    $c.Vol.Value = [Math]::Max(0, [Math]::Min(100, [int]$script:S.Volume)); $c.Vol.Width = Px 170; $c.Vol.Anchor = 'Left'
    $c.Vol.BackColor = [System.Drawing.SystemColors]::Window
    # let go of the slider to hear the new volume
    $c.Vol.add_MouseUp({ param($s, $e) $old = $script:S.Volume; $script:S.Volume = $s.Value; Play-Sfx 'ding'; $script:S.Volume = $old })
    & $add 'Volume of Tinop sounds (music has its own)' $c.Vol
    $c.PauseM = & $chk 'Pause videos (YouTube and others) when a break starts - your music keeps playing' ([bool]$script:S.PauseMedia); & $add $c.PauseM $null
    $c.PauseMusic = & $chk 'Pause music too' ([bool]$script:S.PauseMusicToo); & $add $c.PauseMusic $null
    $c.PauseMusic.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, (Px 2))
    $c.ResumeM = & $chk 'Play them again when the break ends' ([bool]$script:S.ResumeMedia); & $add $c.ResumeM $null
    $c.ResumeM.Margin = [System.Windows.Forms.Padding]::new((Px 20), (Px 2), 0, (Px 2))
    # focus music: a summary and a button that opens its own small window
    $mus = [System.Windows.Forms.FlowLayoutPanel]::new(); $mus.AutoSize = $true; $mus.WrapContents = $false; $mus.Anchor = 'Left'
    $mus.Margin = [System.Windows.Forms.Padding]::new(0, (Px 4), 0, (Px 2))
    $c.MusicBtn = [System.Windows.Forms.Button]::new(); $c.MusicBtn.Text = 'Focus music...'; $c.MusicBtn.AutoSize = $true
    $c.MusicBtn.Margin = [System.Windows.Forms.Padding]::new(0)
    $c.MusicSum = [System.Windows.Forms.Label]::new(); $c.MusicSum.Text = Get-MusicSummary; $c.MusicSum.AutoSize = $true; $c.MusicSum.UseMnemonic = $false
    $c.MusicSum.ForeColor = [System.Drawing.SystemColors]::GrayText; $c.MusicSum.Margin = [System.Windows.Forms.Padding]::new((Px 8), (Px 7), 0, 0)
    $mus.Controls.AddRange(@($c.MusicBtn, $c.MusicSum))
    $c.MusicBtn.add_Click({ param($s, $e) if (Show-MusicSettings $s.FindForm()) { $script:SetCtl.MusicSum.Text = Get-MusicSummary } })
    & $add $mus $null

    # every tab the same size: big enough for the fullest one
    $maxW = 0; $maxH = 0
    foreach ($tb in $tables) { $sz = $tb.GetPreferredSize([System.Drawing.Size]::new(10000, 10000)); $maxW = [Math]::Max($maxW, $sz.Width); $maxH = [Math]::Max($maxH, $sz.Height) }
    $tabs.Size = [System.Drawing.Size]::new(600, 400); $null = $tabs.Handle
    $chromeW = $tabs.Width - $tabs.DisplayRectangle.Width; $chromeH = $tabs.Height - $tabs.DisplayRectangle.Height
    $tabs.Size = [System.Drawing.Size]::new($maxW + $chromeW + (Px 28), $maxH + $chromeH + (Px 26))
    [void]$outer.Controls.Add($tabs)
    # reopen where you left off (the welcome screen always starts on Schedule)
    if (-not $FirstRun -and $script:SettingsTab -ge 0 -and $script:SettingsTab -lt $tabs.TabCount) { $tabs.SelectedIndex = $script:SettingsTab }
    $tabs.add_SelectedIndexChanged({ param($s, $e) $script:SettingsTab = $s.SelectedIndex })
    $c.Tabs = $tabs

    # below the tabs: start with Windows, then Save / Cancel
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
    $ok = [System.Windows.Forms.Button]::new(); $ok.Text = 'Save'; $ok.AutoSize = $true
    $cancel = [System.Windows.Forms.Button]::new(); $cancel.Text = 'Cancel'; $cancel.AutoSize = $true
    $cancel.DialogResult = 'Cancel'
    $btns.Controls.Add($ok); $btns.Controls.Add($cancel)
    [void]$outer.Controls.Add($btns)
    $f.AcceptButton = $ok; $f.CancelButton = $cancel
    $f.Controls.Add($outer)
    $script:SetCtl = $c
    & $script:SyncHotKeys
    $ok.add_Click({
        param($s, $e)
        $x = [TimeSpan]::Zero
        if ($script:SetCtl.Hours.Checked -and (-not [TimeSpan]::TryParse($script:SetCtl.Start.Text, [ref]$x) -or -not [TimeSpan]::TryParse($script:SetCtl.End.Text, [ref]$x))) {
            $script:SetCtl.Tabs.SelectedIndex = 0; [void]$script:SetCtl.Start.Focus()   # the times are on the Schedule tab
            [void][System.Windows.Forms.MessageBox]::Show($s.FindForm(), 'Please enter times like 07:30 and 22:00.', 'Tinop')
            return
        }
        $s.FindForm().DialogResult = [System.Windows.Forms.DialogResult]::OK
    })

    if ($NoShow) { $f.Dispose(); return }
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
