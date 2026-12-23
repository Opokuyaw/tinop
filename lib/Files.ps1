# Tinop - Files.ps1
# Saving and reading Tinop's own files (your history, your settings, what Tinop was doing), so that a power cut or
# a crash can't lose them.
# Loaded by Tinop.ps1 (which lists the order); uses everything loaded before it.
#
# Saving: the new version is written next to the old one and pushed all the way onto the disk, and only then takes
# its place. The version before it stays as <file>.bak. So at every moment there is at least one complete file.
# Reading: a file that got damaged anyway (empty, cut off, or full of zeros after a power cut) is put aside as
# <name>.damaged.json, and the newest good copy is used: the .bak, else a daily copy from the backup folder.

$BackupDir = Join-Path $DataDir 'backup'
$script:DailyCopies = 7                                       # how many are kept of each file
$script:FileNotes = [System.Collections.ArrayList]::new()     # what to tell you about damaged files: @{ Title; Text } (see Get-StartNote)

# A file's text, also while another program (a virus scanner, say) has it open. A busy file gets a second to come free.
function Read-FileText([string]$path) {
    for ($try = 1; ; $try++) {
        try {
            $fs = [IO.FileStream]::new($path, 'Open', 'Read', 'ReadWrite, Delete')
            try { return [IO.StreamReader]::new($fs, [Text.Encoding]::UTF8).ReadToEnd() } finally { $fs.Dispose() }
        } catch [IO.IOException] { if ($try -ge 5) { throw }; Start-Sleep -Milliseconds 200 }
    }
}
# What a file's text says, as an object with named values. Nothing when the text is damaged.
function ConvertFrom-FileText([string]$text) {
    try { $j = $text | ConvertFrom-Json } catch { return }
    if ($j -is [System.Management.Automation.PSCustomObject]) { $j }
}

# One copy a day of a good file, in the backup folder.
function Get-DailyCopies([string]$path) {
    $name = [IO.Path]::GetFileNameWithoutExtension($path)
    if (Test-Path -LiteralPath $BackupDir) {
        Get-ChildItem -LiteralPath $BackupDir -Filter "$name-????-??-??.json" -File | Sort-Object Name -Descending | ForEach-Object { $_.FullName }   # newest first
    }
}
function Save-DailyCopy([string]$path) {
    try {
        $to = Join-Path $BackupDir ('{0}-{1:yyyy-MM-dd}.json' -f [IO.Path]::GetFileNameWithoutExtension($path), (Get-Date))
        if ((Test-Path -LiteralPath $to) -or -not (Test-Path -LiteralPath $path)) { return }
        [void][IO.Directory]::CreateDirectory($BackupDir)
        [IO.File]::Copy($path, $to)
        Get-DailyCopies $path | Select-Object -Skip $script:DailyCopies | ForEach-Object { Remove-Item -LiteralPath $_ -Force }
    } catch { Write-Log "daily copy: $_" }
}

# Saves $data as JSON (throws when it can't). -Daily also keeps a copy a day; -Compact leaves out the layout.
function Save-JsonFile([string]$path, $data, [switch]$Daily, [switch]$Compact) {
    $json = ConvertTo-Json -InputObject $data -Depth 4 -Compress:$Compact
    if ($Daily) { Save-DailyCopy $path }                      # (of the version about to be replaced)
    $w = [IO.StreamWriter]::new("$path.new", $false, [Text.UTF8Encoding]::new($true))
    try { $w.Write($json); $w.Flush(); $w.BaseStream.Flush($true) } finally { $w.Dispose() }   # Flush($true) = really on the disk
    if (-not (Test-Path -LiteralPath $path)) { [IO.File]::Move("$path.new", $path); return }
    for ($try = 1; $try -le 4; $try++) {
        try { [IO.File]::Replace("$path.new", $path, "$path.bak", $true); return } catch { Start-Sleep -Milliseconds 100 }   # (busy for a moment?)
    }
    [IO.File]::Copy("$path.new", $path, $true)                # can't be swapped (some network folders): copy it instead
}

# Reads a file saved like that: @{ Data; Copy; Damaged }. Copy = when the copy was made that had to be used instead of
# the file itself; Damaged = the file was damaged. Data is $null if no copy was any good either. No such file: nothing.
function Read-JsonFile([string]$path, [switch]$Daily) {
    $name = Split-Path $path -Leaf; $damaged = $false
    if (Test-Path -LiteralPath $path) {
        try {
            $j = ConvertFrom-FileText (Read-FileText $path)
            if ($j) { if ($Daily) { Save-DailyCopy $path }; return @{ Data = $j } }
            $damaged = $true
            Write-Log "$name is damaged ($((Get-Item -LiteralPath $path).Length) bytes); looking for a copy"
            Move-Item -LiteralPath $path -Destination ($path -replace '\.json$', '.damaged.json') -Force    # out of the way, so it never replaces a good copy
        } catch { Write-Log "${name}: $_" }
    }
    foreach ($copy in @("$path.new", "$path.bak") + @(Get-DailyCopies $path)) {
        if (-not $copy -or -not (Test-Path -LiteralPath $copy)) { continue }
        $j = $null; try { $j = ConvertFrom-FileText (Read-FileText $copy) } catch {}
        if (-not $j) { continue }
        Write-Log "${name}: using $(Split-Path $copy -Leaf)"
        try { if (-not (Test-Path -LiteralPath $path)) { [IO.File]::Copy($copy, $path) } } catch { Write-Log "${name}: $_" }    # back in its place
        return @{ Data = $j; Copy = (Get-Item -LiteralPath $copy).LastWriteTime; Damaged = $damaged }
    }
    if ($damaged) { @{ Data = $null; Damaged = $true } }
}

# Something to tell you when Tinop starts: a file was damaged, and what became of it.
function Add-FileNote($read, [string]$safe, [string]$lost, [string]$lostText) {
    if (-not $read.Damaged) { return }
    if (-not $read.Data) { [void]$script:FileNotes.Add(@{ Title = $lost; Text = $lostText }); return }
    $c = $read.Copy; $today = (Get-Date).Date
    $when = $(if ($c.Date -eq $today) { $c.ToString('t') + ' today' } elseif ($c.Date -eq $today.AddDays(-1)) { 'yesterday at ' + $c.ToString('t') } else { $c.ToString('dddd d MMMM') })
    [void]$script:FileNotes.Add(@{ Title = $safe; Text = "A file got damaged (a power cut can do that), so Tinop put back the copy from $when." })
}
