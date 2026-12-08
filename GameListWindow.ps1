# The "Edit game list" window for HDR Valet: a list of your games with an HDR tick box each.
# Dot-sourced by Watch-Hdr.ps1 (uses its $ListPath, Write-Log and Start-Scan). Changes are saved to
# hdr-games.csv as soon as you make them; the window reloads by itself when a scan changes the list.

$script:glForm = $null
$script:glStamp = $null
$script:glLoading = $false

function Test-Yes([string]$v) { $v -match '^\s*(yes|y|true|1)\s*$' }

# "Automatic" when the tick matches what the library says, "You" when you changed it.
function Update-ChosenBy($row) {
    $was = $script:glLoading; $script:glLoading = $true
    $row['ChosenBy'] = if ($row['Launcher'] -eq 'Manual') { 'You (added)' }
        elseif (-not $row['AutoHDR'] -or ([bool]$row['HDR'] -eq (Test-Yes $row['AutoHDR']))) { 'Automatic' }
        else { 'You' }
    $script:glLoading = $was
}

function Import-GameListTable {
    $t = $script:glTable; $g = $script:glGrid
    $keep = if ($g.CurrentRow -and $g.CurrentRow.DataBoundItem) { $g.CurrentRow.DataBoundItem.Row['InstallPath'] }
    $top = $g.FirstDisplayedScrollingRowIndex
    $script:glLoading = $true
    try {
        $t.BeginLoadData(); $t.Clear()
        if (Test-Path $ListPath) {
            foreach ($r in Import-Csv $ListPath -Encoding UTF8) {
                $auto = if ($r.PSObject.Properties['AutoHDR']) { [string]$r.AutoHDR } else { '' }
                [void]$t.Rows.Add([bool](Test-Yes $r.HDR), $r.Name, $r.Launcher, $(if ($r.Support -eq 'Limited') { 'Yes' } else { $r.Support }), '', $auto, $r.InstallPath)
            }
        }
        $t.EndLoadData()
        foreach ($row in $t.Rows) { Update-ChosenBy $row }
        $script:glStamp = if (Test-Path $ListPath) { (Get-Item $ListPath).LastWriteTimeUtc } else { $null }
    } finally { $script:glLoading = $false }
    if ($keep) { Select-GameRow $keep }
    if ($top -ge 0 -and $top -lt $g.RowCount) { try { $g.FirstDisplayedScrollingRowIndex = $top } catch { } }
    Update-GameListStatus
}

function Save-GameListTable {
    $rows = foreach ($r in $script:glTable.Rows) {
        [pscustomobject]@{ HDR = $(if ($r['HDR']) { 'Yes' } else { 'No' }); Name = $r['Name']; Launcher = $r['Launcher']
                           Support = $r['Support']; AutoHDR = $r['AutoHDR']; InstallPath = $r['InstallPath'] }
    }
    $csv = @($rows | Sort-Object Name | Select-Object HDR, Name, Launcher, Support, AutoHDR, InstallPath | ConvertTo-Csv -NoTypeInformation)
    $tmp = "$ListPath.tmp"
    $csv | Set-Content -LiteralPath $tmp -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $ListPath -Force
    $script:glStamp = (Get-Item $ListPath).LastWriteTimeUtc
    Update-GameListStatus
}

function Update-GameListStatus {
    $all = $script:glTable.Rows.Count
    $on = @($script:glTable.Rows | Where-Object { $_['HDR'] }).Count
    $shown = $script:glTable.DefaultView.Count
    $script:glStatus.Text = "$on of $all games switch HDR on." + $(if ($shown -ne $all) { "  Showing $shown." } else { '' })
    $row = Get-SelectedGameRow
    $script:glRemove.Enabled = [bool]($row -and $row['Launcher'] -eq 'Manual')
}

function Update-GameListFilter {
    $parts = @()
    $q = $script:glSearch.Text.Trim()
    if ($q) {
        $esc = ($q -replace "'", "''") -replace '([\[\]\*%])', '[$1]'
        $parts += "(Name LIKE '*$esc*' OR Launcher LIKE '*$esc*')"
    }
    if ($script:glOnlyHdr.Checked) { $parts += "Support = 'Yes'" }
    $script:glTable.DefaultView.RowFilter = $parts -join ' AND '
    Update-GameListStatus
}

function Get-SelectedGameRow {
    $c = $script:glGrid.CurrentRow
    if ($c -and $c.DataBoundItem) { return $c.DataBoundItem.Row }
    return $null
}

function Select-GameRow([string]$path) {
    foreach ($gr in $script:glGrid.Rows) {
        if ($gr.DataBoundItem -and $gr.DataBoundItem.Row['InstallPath'] -eq $path) {
            $script:glGrid.CurrentCell = $gr.Cells[1]
            return
        }
    }
}

# Small "what's this game called?" prompt.
function Read-GameName([string]$suggested) {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Add game'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterParent'; $f.ShowInTaskbar = $false; $f.Font = $script:glForm.Font
    $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'; $f.Padding = New-Object System.Windows.Forms.Padding 12
    $p = New-Object System.Windows.Forms.TableLayoutPanel
    $p.AutoSize = $true; $p.ColumnCount = 1
    $l = New-Object System.Windows.Forms.Label; $l.Text = 'Game name:'; $l.AutoSize = $true
    $tb = New-Object System.Windows.Forms.TextBox; $tb.Text = $suggested; $tb.Width = [int](320 * $script:glScale)
    $b = New-Object System.Windows.Forms.FlowLayoutPanel; $b.AutoSize = $true; $b.FlowDirection = 'RightToLeft'; $b.Dock = 'Fill'
    $cancel = New-Object System.Windows.Forms.Button; $cancel.Text = 'Cancel'; $cancel.DialogResult = 'Cancel'; $cancel.AutoSize = $true
    $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'Add'; $ok.DialogResult = 'OK'; $ok.AutoSize = $true
    $b.Controls.AddRange(@($cancel, $ok))
    $p.Controls.Add($l); $p.Controls.Add($tb); $p.Controls.Add($b)
    $f.Controls.Add($p); $f.AcceptButton = $ok; $f.CancelButton = $cancel
    try {
        if ($f.ShowDialog($script:glForm) -eq 'OK' -and $tb.Text.Trim()) { return $tb.Text.Trim() }
        return $null
    } finally { $f.Dispose() }
}

function Add-GameByExe {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = "Choose the game's .exe"; $dlg.Filter = 'Programs (*.exe)|*.exe'
    try { if ($dlg.ShowDialog($script:glForm) -ne 'OK') { return }; $exe = $dlg.FileName } finally { $dlg.Dispose() }
    $folder = Split-Path $exe -Parent

    # Already in the list? Then just make sure it's ticked.
    foreach ($r in $script:glTable.Rows) {
        $p = ([string]$r['InstallPath']).TrimEnd('\')
        if ($p -and ($folder -eq $p -or $folder.StartsWith("$p\", [StringComparison]::OrdinalIgnoreCase))) {
            if (-not $r['HDR']) { $r['HDR'] = $true; Update-ChosenBy $r; Save-GameListTable }
            $script:glSearch.Text = ''; $script:glOnlyHdr.Checked = $false
            Select-GameRow $r['InstallPath']
            [void][System.Windows.Forms.MessageBox]::Show($script:glForm, "$($r['Name']) is already in the list, and HDR is ticked for it.", 'Add game')
            return
        }
    }

    $guess = (Get-Item -LiteralPath $exe).VersionInfo.ProductName
    if (-not $guess -or $guess -match 'unreal|unity|engine|launcher') {
        $guess = Split-Path $folder -Leaf
        if ($guess -match '^(bin|x64|win64|binaries)$') { $guess = Split-Path (Split-Path (Split-Path $folder -Parent) -Parent) -Leaf }
    }
    $name = Read-GameName $guess
    if (-not $name) { return }
    $row = $script:glTable.Rows.Add($true, $name, 'Manual', 'Unknown', '', '', $folder)
    Update-ChosenBy $row
    Save-GameListTable
    $script:glSearch.Text = ''; $script:glOnlyHdr.Checked = $false
    Select-GameRow $folder
    Write-Log "Added game by hand: $name ($folder)"
}

function Remove-SelectedGame {
    $r = Get-SelectedGameRow
    if (-not $r -or $r['Launcher'] -ne 'Manual') { return }
    $ans = [System.Windows.Forms.MessageBox]::Show($script:glForm, "Remove $($r['Name']) from the list?", 'Remove game', 'YesNo', 'Question')
    if ($ans -ne 'Yes') { return }
    $script:glTable.Rows.Remove($r)
    Save-GameListTable
}

function Reset-SelectedGame {
    $r = Get-SelectedGameRow
    if (-not $r -or -not $r['AutoHDR']) { return }
    $r['HDR'] = [bool](Test-Yes $r['AutoHDR']); Update-ChosenBy $r; Save-GameListTable
}

# Called every second by the tray app: reload if something else (a scan) changed the list.
function Sync-GameListWindow {
    if (-not $script:glForm -or $script:glForm.IsDisposed -or -not (Test-Path $ListPath)) { return }
    if ((Get-Item $ListPath).LastWriteTimeUtc -ne $script:glStamp) { Import-GameListTable }
}

function Show-GameListWindow {
    if ($script:glForm -and -not $script:glForm.IsDisposed) {
        if ($script:glForm.WindowState -eq 'Minimized') { $script:glForm.WindowState = 'Normal' }
        $script:glForm.Activate(); return
    }
    $gfx = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $script:glScale = $gfx.DpiX / 96; $gfx.Dispose()
    $S = { param($n) [int]($n * $script:glScale) }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'HDR Valet - Games'
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 9.75)
    $f.Size = New-Object System.Drawing.Size (& $S 860), (& $S 600)
    $f.MinimumSize = New-Object System.Drawing.Size (& $S 560), (& $S 360)
    $f.StartPosition = 'CenterScreen'
    $ico = Join-Path $PSScriptRoot 'hdr-icon.ico'
    if (Test-Path $ico) { $f.Icon = New-Object System.Drawing.Icon $ico }
    $script:glForm = $f

    $root = New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock = 'Fill'; $root.ColumnCount = 1; $root.RowCount = 4
    $root.Padding = New-Object System.Windows.Forms.Padding (& $S 10)
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle 'AutoSize'))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle 'AutoSize'))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle 'Percent', 100))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle 'AutoSize'))

    $intro = New-Object System.Windows.Forms.Label
    $intro.AutoSize = $true; $intro.MaximumSize = New-Object System.Drawing.Size (& $S 820), 0
    $intro.Margin = New-Object System.Windows.Forms.Padding 0, 0, 0, (& $S 8)
    $intro.Text = "Ticked games turn HDR on while they're running. Games with native HDR are ticked for you, " +
                  "and anything you change here stays the way you set it. Using an HDR mod (like RenoDX), " +
                  "RTX HDR or Windows Auto HDR? Tick that game too, since they all need Windows HDR on."

    # Search + filter
    $top = New-Object System.Windows.Forms.FlowLayoutPanel
    $top.AutoSize = $true; $top.Dock = 'Fill'; $top.WrapContents = $false; $top.Margin = New-Object System.Windows.Forms.Padding 0
    $search = New-Object System.Windows.Forms.TextBox; $search.Width = & $S 280
    $only = New-Object System.Windows.Forms.CheckBox; $only.Text = 'Only Native HDR Games'; $only.AutoSize = $true
    $only.Margin = New-Object System.Windows.Forms.Padding (& $S 12), (& $S 4), 0, 0
    $top.Controls.AddRange(@($search, $only))
    $script:glSearch = $search; $script:glOnlyHdr = $only

    # The list
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('HDR', [bool]);         [void]$t.Columns.Add('Name', [string])
    [void]$t.Columns.Add('Launcher', [string]);  [void]$t.Columns.Add('Support', [string])
    [void]$t.Columns.Add('ChosenBy', [string]);  [void]$t.Columns.Add('AutoHDR', [string])
    [void]$t.Columns.Add('InstallPath', [string])
    $t.DefaultView.Sort = 'Name ASC'
    $script:glTable = $t

    $g = New-Object System.Windows.Forms.DataGridView
    $g.Dock = 'Fill'; $g.AutoGenerateColumns = $false
    $g.AllowUserToAddRows = $false; $g.AllowUserToDeleteRows = $false; $g.AllowUserToResizeRows = $false
    $g.RowHeadersVisible = $false; $g.SelectionMode = 'FullRowSelect'; $g.MultiSelect = $false
    $g.BackgroundColor = [System.Drawing.SystemColors]::Window; $g.BorderStyle = 'FixedSingle'
    $g.CellBorderStyle = 'SingleHorizontal'; $g.GridColor = [System.Drawing.Color]::FromArgb(232, 232, 232)
    $g.ColumnHeadersHeightSizeMode = 'AutoSize'
    $g.AlternatingRowsDefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(248, 248, 248)
    $g.DefaultCellStyle.SelectionBackColor = [System.Drawing.Color]::FromArgb(204, 228, 247)
    $g.DefaultCellStyle.SelectionForeColor = [System.Drawing.SystemColors]::ControlText
    $g.RowTemplate.Height = & $S 26
    $cols = @(
        @{ P = 'HDR';         H = 'HDR';        W = 52;  Tip = 'Tick to turn HDR on while this game runs' },
        @{ P = 'Name';        H = 'Game';       Fill = 45 },
        @{ P = 'Launcher';    H = 'Launcher';   W = 120 },
        @{ P = 'Support';     H = 'Native HDR'; W = 100; Tip = 'Whether the game has its own HDR mode (from PCGamingWiki, CC BY-NC-SA 3.0)' },
        @{ P = 'ChosenBy';    H = 'Set by';     W = 95;  Tip = 'Automatic: follows the HDR library. You: your choice, kept from now on.' },
        @{ P = 'InstallPath'; H = 'Folder';     Fill = 55 }
    )
    foreach ($c in $cols) {
        $col = if ($c.P -eq 'HDR') { New-Object System.Windows.Forms.DataGridViewCheckBoxColumn } else { New-Object System.Windows.Forms.DataGridViewTextBoxColumn }
        $col.DataPropertyName = $c.P; $col.HeaderText = $c.H; $col.Name = $c.P
        $col.SortMode = 'Automatic'; $col.ReadOnly = ($c.P -ne 'HDR')
        if ($c.Fill) { $col.AutoSizeMode = 'Fill'; $col.FillWeight = $c.Fill } else { $col.Width = & $S $c.W }
        if ($c.Tip) { $col.ToolTipText = $c.Tip }
        [void]$g.Columns.Add($col)
    }
    $g.Columns['InstallPath'].DefaultCellStyle.ForeColor = [System.Drawing.Color]::FromArgb(64, 64, 64)
    $g.DataSource = $t
    $script:glGrid = $g

    # Right-click menu on a game
    $cm = New-Object System.Windows.Forms.ContextMenuStrip
    $cmFolder = $cm.Items.Add('Open game folder')
    $cmReset  = $cm.Items.Add('Use automatic setting')
    $cmRemove = $cm.Items.Add('Remove from list')
    $cm.add_Opening({ param($s, $e)
        $r = Get-SelectedGameRow
        if (-not $r) { $e.Cancel = $true; return }
        $cmReset.Enabled = [bool]($r['AutoHDR'] -and $r['ChosenBy'] -eq 'You')
        $cmRemove.Enabled = ($r['Launcher'] -eq 'Manual')
    }.GetNewClosure())
    $cmFolder.add_Click({ $r = Get-SelectedGameRow; if ($r -and (Test-Path -LiteralPath $r['InstallPath'])) { Start-Process explorer.exe -ArgumentList "`"$($r['InstallPath'])`"" } })
    $cmReset.add_Click({ Reset-SelectedGame })
    $cmRemove.add_Click({ Remove-SelectedGame })
    $g.ContextMenuStrip = $cm

    # Bottom: buttons + status
    $bottom = New-Object System.Windows.Forms.TableLayoutPanel
    $bottom.AutoSize = $true; $bottom.Dock = 'Fill'; $bottom.ColumnCount = 2; $bottom.Margin = New-Object System.Windows.Forms.Padding 0, (& $S 8), 0, 0
    [void]$bottom.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Percent', 100))
    [void]$bottom.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'AutoSize'))
    $left = New-Object System.Windows.Forms.FlowLayoutPanel; $left.AutoSize = $true; $left.WrapContents = $false; $left.Margin = New-Object System.Windows.Forms.Padding 0
    $mk = { param($text) $b = New-Object System.Windows.Forms.Button; $b.Text = $text; $b.AutoSize = $true; $b.Padding = New-Object System.Windows.Forms.Padding (& $S 6), (& $S 2), (& $S 6), (& $S 2); $b }
    $add = & $mk 'Add game...'; $rem = & $mk 'Remove'; $scan = & $mk 'Scan for new games'; $close = & $mk 'Close'
    $status = New-Object System.Windows.Forms.Label; $status.AutoSize = $true; $status.Anchor = 'Left'
    $status.Margin = New-Object System.Windows.Forms.Padding (& $S 12), (& $S 8), 0, 0; $status.ForeColor = [System.Drawing.Color]::FromArgb(64, 64, 64)
    $left.Controls.AddRange(@($add, $rem, $scan, $status))
    $bottom.Controls.Add($left, 0, 0); $bottom.Controls.Add($close, 1, 0)
    $script:glRemove = $rem; $script:glStatus = $status

    $root.Controls.Add($intro, 0, 0); $root.Controls.Add($top, 0, 1); $root.Controls.Add($g, 0, 2); $root.Controls.Add($bottom, 0, 3)
    $f.Controls.Add($root)
    $f.CancelButton = $close

    # Events
    $g.add_CurrentCellDirtyStateChanged({ if ($script:glGrid.IsCurrentCellDirty) { [void]$script:glGrid.CommitEdit('CurrentCellChange') } })
    $g.add_CellValueChanged({ param($s, $e)
        if ($script:glLoading -or $e.RowIndex -lt 0 -or $script:glGrid.Columns[$e.ColumnIndex].Name -ne 'HDR') { return }
        try {
            $r = $script:glGrid.Rows[$e.RowIndex].DataBoundItem.Row
            Update-ChosenBy $r; Save-GameListTable
        } catch { Write-Log "Could not save the game list: $($_.Exception.Message)" }
    })
    $g.add_CellMouseDown({ param($s, $e)   # right-click selects the game under the mouse
        if ($e.Button -eq 'Right' -and $e.RowIndex -ge 0) { $script:glGrid.CurrentCell = $script:glGrid.Rows[$e.RowIndex].Cells[1] }
    })
    $g.add_CurrentCellChanged({ if (-not $script:glLoading) { Update-GameListStatus } })
    $search.add_TextChanged({ Update-GameListFilter })
    $only.add_CheckedChanged({ Update-GameListFilter })
    $add.add_Click({ try { Add-GameByExe } catch { Write-Log "Add game failed: $($_.Exception.Message)" } })
    $rem.add_Click({ try { Remove-SelectedGame } catch { Write-Log "Remove game failed: $($_.Exception.Message)" } })
    $scan.add_Click({ Start-Scan $true })
    $close.add_Click({ $script:glForm.Close() })
    $f.add_Shown({
        # Placeholder text in the search box
        $sig = '[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, string l);'
        if (-not ('HdrCue.U' -as [type])) { Add-Type -Namespace HdrCue -Name U -MemberDefinition $sig }
        [void][HdrCue.U]::SendMessage($script:glSearch.Handle, 0x1501, [IntPtr]1, 'Search games')
        $script:glGrid.Focus()
    })
    $f.add_FormClosed({ $script:glForm = $null })

    Import-GameListTable
    if ($g.RowCount) { $g.CurrentCell = $g.Rows[0].Cells[1] }
    $f.Show()
    $f.Activate()
}
