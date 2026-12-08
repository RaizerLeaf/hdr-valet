# HDR Valet updater: downloads the latest release from GitHub and installs it over this folder.
# Runs only when you choose "Update now" (in the notification or the tray menu). Your game list,
# settings and log are kept, and so is your HDR library if it's newer than the one in the release.
param(
    [string]$AppDir = $PSScriptRoot,
    [string]$Repo = 'RaizerLeaf/hdr-valet',
    [switch]$NoInstall,     # for testing: copy the new files but don't restart HDR Valet
    [switch]$AutoClose      # for testing: close the window when done
)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Write-UpdateLog([string]$m) {
    try { Add-Content (Join-Path $AppDir 'watcher.log') ("{0:yyyy-MM-dd HH:mm:ss}  Update: {1}" -f (Get-Date), $m) } catch { }
}

# ---- Small progress window ----
$gfx = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $k = $gfx.DpiX / 96; $gfx.Dispose()
$f = New-Object System.Windows.Forms.Form
$f.Text = 'HDR Valet update'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
$f.StartPosition = 'CenterScreen'; $f.Font = New-Object System.Drawing.Font('Segoe UI', 9.75)
$f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
$ico = Join-Path $AppDir 'hdr-icon.ico'; if (Test-Path $ico) { $f.Icon = New-Object System.Drawing.Icon $ico }
$p = New-Object System.Windows.Forms.FlowLayoutPanel
$p.FlowDirection = 'TopDown'; $p.WrapContents = $false; $p.AutoSize = $true
$p.Padding = New-Object System.Windows.Forms.Padding ([int](16 * $k))
$status = New-Object System.Windows.Forms.Label
$status.AutoSize = $true; $status.MaximumSize = New-Object System.Drawing.Size ([int](380 * $k)), 0
$status.MinimumSize = New-Object System.Drawing.Size ([int](380 * $k)), 0
$bar = New-Object System.Windows.Forms.ProgressBar
$bar.Style = 'Marquee'; $bar.Width = [int](380 * $k); $bar.Margin = New-Object System.Windows.Forms.Padding 0, ([int](10 * $k)), 0, 0
$close = New-Object System.Windows.Forms.Button
$close.Text = 'Close'; $close.AutoSize = $true; $close.Visible = $false; $close.Margin = New-Object System.Windows.Forms.Padding 0, ([int](12 * $k)), 0, 0
$close.add_Click({ $f.Close() })
$p.Controls.AddRange(@($status, $bar, $close)); $f.Controls.Add($p)
$f.Show(); $f.Activate()

function Set-Status([string]$t) { $status.Text = $t; [System.Windows.Forms.Application]::DoEvents() }
function Complete-Window([string]$t) {
    $status.Text = $t; $bar.Visible = $false; $close.Visible = $true; $f.AcceptButton = $close; [void]$close.Focus()
    if ($AutoClose) { "RESULT: $t"; $f.Close(); return }
    while ($f.Visible) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
}

# ---- Update ----
try {
    Set-Status 'Checking for the latest version...'
    $current = ''   # unknown (e.g. a damaged install) means: install the latest
    $main = Join-Path $AppDir 'Watch-Hdr.ps1'
    if (Test-Path $main) { $current = [regex]::Match([IO.File]::ReadAllText($main), "AppVersion = '([\d.]+)'").Groups[1].Value }
    $ua = "HDRValet/$current (+https://github.com/$Repo)"
    $r = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -TimeoutSec 30 -UseBasicParsing `
        -Headers @{ 'User-Agent' = $ua; 'Accept' = 'application/vnd.github+json' }
    $latest = ([string]$r.tag_name) -replace '^v', ''
    if ($current -and [version]$latest -le [version]$current) { Complete-Window "You already have the latest version (v$current)."; return }

    # Only the release's own zip, straight from this project's GitHub releases.
    $asset = @($r.assets | Where-Object { $_.name -like 'HDR-Valet-*.zip' })[0]
    if (-not $asset) { throw 'the release has no download file' }
    $url = [string]$asset.browser_download_url
    if (-not $url.StartsWith("https://github.com/$Repo/releases/download/", [StringComparison]::OrdinalIgnoreCase)) { throw 'unexpected download address' }

    Set-Status "Downloading HDR Valet $latest..."
    $tmp = Join-Path $env:TEMP "HDRValet-update-$latest"
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory $tmp -Force | Out-Null
    $zip = Join-Path $tmp $asset.name
    Invoke-WebRequest $url -OutFile $zip -Headers @{ 'User-Agent' = $ua } -TimeoutSec 120 -UseBasicParsing
    if ([string]$asset.digest -match '^sha256:([0-9a-fA-F]{64})$') {
        if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $Matches[1].ToUpperInvariant()) { throw 'the download is damaged (checksum mismatch)' }
    }

    Set-Status 'Unpacking...'
    $x = Join-Path $tmp 'files'
    Expand-Archive $zip $x -Force
    $src = (Get-ChildItem $x -Recurse -Filter 'Watch-Hdr.ps1' | Select-Object -First 1).DirectoryName
    if (-not $src -or -not (Test-Path (Join-Path $src 'Install-HdrWatcher.ps1'))) { throw "the download doesn't look like HDR Valet" }

    Set-Status "Installing HDR Valet $latest..."
    $published = try { [datetime]$r.published_at } catch { Get-Date }
    foreach ($file in Get-ChildItem $src -Recurse -File) {
        $rel = $file.FullName.Substring($src.Length).TrimStart('\')
        $dest = Join-Path $AppDir $rel
        if ($rel -eq 'hdr-library.csv' -and (Test-Path $dest) -and (Get-Item $dest).LastWriteTime -gt $published) { continue }   # yours is newer
        New-Item -ItemType Directory (Split-Path $dest) -Force | Out-Null
        Copy-Item $file.FullName $dest -Force
    }
    Get-ChildItem $AppDir -File | Unblock-File -ErrorAction SilentlyContinue
    Write-UpdateLog "installed the files for v$latest"

    if (-not $NoInstall) {
        Set-Status 'Restarting HDR Valet...'
        $psi = New-Object System.Diagnostics.ProcessStartInfo "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $AppDir 'Install-HdrWatcher.ps1')`""
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $proc = [System.Diagnostics.Process]::Start($psi)
        while (-not $proc.HasExited) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
        if ($proc.ExitCode -ne 0) { throw "the restart step failed (code $($proc.ExitCode))" }
    }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Write-UpdateLog $(if ($current) { "updated from v$current to v$latest" } else { "installed v$latest" })
    Complete-Window "HDR Valet is updated to v$latest."
} catch {
    Write-UpdateLog "failed: $($_.Exception.Message)"
    Complete-Window ("The update didn't work: $($_.Exception.Message)`n`n" +
        "You can try again from the tray menu, or download it yourself from github.com/$Repo/releases.")
}
