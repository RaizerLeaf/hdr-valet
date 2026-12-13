# HDR Valet: tray app that turns Windows HDR on while a game marked HDR=Yes in hdr-games.csv is
# running, and back off once it closes (even if HDR was already on before the game started).
param(
    [string]$ListPath = (Join-Path $PSScriptRoot 'hdr-games.csv'),
    [double]$PollSeconds = 1,
    # Games that close within LauncherSeconds of starting are often a launcher handing off to the real
    # game, so HDR waits OffDelaySeconds before turning off. After a real play session it turns off at once.
    [int]$OffDelaySeconds = 8,
    [int]$LauncherSeconds = 30,
    # Set by the login task. After Exit from the tray menu, automatic starts are skipped until Windows
    # restarts; starting it from the Start menu always works.
    [switch]$Auto
)

$AppVersion = '1.1.7'          # must match the GitHub release tag (v1.1.7) when publishing
$UpdateRepo = 'RaizerLeaf/hdr-valet'

$ExitFlag = Join-Path $PSScriptRoot 'exited.flag'
if (Test-Path $ExitFlag) {
    if ($Auto) {
        $boot = try { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime } catch { [datetime]::MinValue }
        if ((Get-Item $ExitFlag).LastWriteTime -gt $boot) { exit 0 }
    }
    Remove-Item $ExitFlag -Force -ErrorAction SilentlyContinue
}

$ErrorActionPreference = 'Stop'
trap {
    try { Add-Content -Path (Join-Path $PSScriptRoot 'watcher.log') -Value ("{0:yyyy-MM-dd HH:mm:ss}  Fatal: {1} (line {2})" -f (Get-Date), $_.Exception.Message, $_.InvocationInfo.ScriptLineNumber) } catch { }
    break
}
. (Join-Path $PSScriptRoot 'HdrDisplay.ps1')
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

$mutex = New-Object System.Threading.Mutex($false, 'Local\HDRValetWatcher')
$owned = $false
for ($i = 0; $i -lt 10 -and -not $owned; $i++) {
    try { $owned = $mutex.WaitOne(500) } catch [System.Threading.AbandonedMutexException] { $owned = $true }  # previous copy was killed
}
if (-not $owned) { exit 0 }   # another copy is running

if (-not ('HdrWatchdog' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

// Logs why the app exits, ignores stray Ctrl+C/Ctrl+Break, and ends the app if its main loop stops
// responding, so the login task can start a fresh copy.
public static class HdrWatchdog {
    delegate bool CtrlHandler(uint type);
    [DllImport("kernel32.dll")] static extern bool SetConsoleCtrlHandler(CtrlHandler h, bool add);
    // Time since boot, not counting sleep or hibernation (100 ns units, like DateTime ticks), so the PC
    // sleeping isn't mistaken for the app hanging (that used to restart it on every wake-up).
    [DllImport("kernel32.dll")] static extern bool QueryUnbiasedInterruptTime(out long t);
    static long Now() { long t; return QueryUnbiasedInterruptTime(out t) ? t : DateTime.UtcNow.Ticks; }
    static CtrlHandler handler;
    static long lastBeat = Now();
    static string logPath;

    public static void Start(string log, int staleSeconds) {
        logPath = log;
        handler = new CtrlHandler(OnCtrl);
        SetConsoleCtrlHandler(handler, true);
        var t = new Thread(() => {
            while (true) {
                Thread.Sleep(10000);
                long age = (Now() - Interlocked.Read(ref lastBeat)) / TimeSpan.TicksPerSecond;
                if (age > staleSeconds) {
                    Log("Stopped responding for " + age + " s - closing so a fresh copy can start");
                    System.Diagnostics.Process.GetCurrentProcess().Kill();
                }
            }
        });
        t.IsBackground = true;
        t.Start();
    }
    public static void Beat() { Interlocked.Exchange(ref lastBeat, Now()); }
    static bool OnCtrl(uint type) {
        string[] names = { "Ctrl+C (ignored)", "Ctrl+Break (ignored)", "its console was closed", "?", "?", "Windows log off", "Windows shut down" };
        Log("Exit signal: " + (type < names.Length ? names[type] : type.ToString()));
        return type <= 1;
    }
    public static void Log(string m) {
        try { File.AppendAllText(logPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + m + Environment.NewLine); } catch { }
    }
}

public static class HdrTrayIcon {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

    // Pixel letters, 4 wide x 9 tall, drawn crisp and scaled by whole pixels.
    static readonly string[][] Glyphs = {
        new[] { "X..X", "X..X", "X..X", "X..X", "XXXX", "X..X", "X..X", "X..X", "X..X" },  // H
        new[] { "XXX.", "X..X", "X..X", "X..X", "X..X", "X..X", "X..X", "X..X", "XXX." },  // D
        new[] { "XXX.", "X..X", "X..X", "X..X", "XXX.", "X.X.", "X..X", "X..X", "X..X" },  // R
    };

    // Draws the letters "HDR" centered in a square icon of the given size.
    public static Icon Make(int size, Color color) {
        using (var bmp = new Bitmap(size, size)) {
            using (var g = Graphics.FromImage(bmp)) {
                g.Clear(Color.Transparent);
                int k = Math.Max(1, size / 16);             // whole-pixel scale
                int gw = 4, gh = 9, gap = 1;
                int total = (3 * gw + 2 * gap) * k;
                int x0 = (size - total) / 2, y0 = (size - gh * k) / 2;
                using (var br = new SolidBrush(color)) {
                    for (int i = 0; i < 3; i++)
                        for (int y = 0; y < gh; y++)
                            for (int x = 0; x < gw; x++)
                                if (Glyphs[i][y][x] == 'X')
                                    g.FillRectangle(br, x0 + (i * (gw + gap) + x) * k, y0 + y * k, k, k);
                }
            }
            IntPtr h = bmp.GetHicon();
            Icon icon = (Icon)Icon.FromHandle(h).Clone();
            DestroyIcon(h);
            return icon;
        }
    }
}
'@
}
[void][HdrTrayIcon]::SetProcessDPIAware()
[System.Windows.Forms.Application]::EnableVisualStyles()

$LogPath = Join-Path $PSScriptRoot 'watcher.log'
function Write-Log([string]$msg) {
    try {
        if ((Test-Path $LogPath) -and (Get-Item $LogPath).Length -gt 512KB) { Move-Item $LogPath "$LogPath.old" -Force }
        Add-Content -Path $LogPath -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $msg)
    } catch { }
}

# Settings: the notifications choice, and which update version you were already told about
$SettingsPath = Join-Path $PSScriptRoot 'settings.json'
$script:Notifications = $true
$script:NotifiedVersion = ''
$script:PauseNightLight = $true
try {
    if (Test-Path $SettingsPath) {
        $s = Get-Content $SettingsPath -Raw | ConvertFrom-Json
        $script:Notifications = [bool]$s.Notifications
        if ($s.PSObject.Properties['NotifiedVersion']) { $script:NotifiedVersion = [string]$s.NotifiedVersion }
        if ($s.PSObject.Properties['PauseNightLight']) { $script:PauseNightLight = [bool]$s.PauseNightLight }
    }
} catch { }
function Save-Settings {
    try { @{ Notifications = $script:Notifications; NotifiedVersion = $script:NotifiedVersion; PauseNightLight = $script:PauseNightLight } | ConvertTo-Json | Set-Content $SettingsPath -Encoding UTF8 } catch { }
}

# Helper programs that live inside game folders but aren't the game.
$Excludes = @('\_CommonRedist\', '\CommonRedist\', '\Redist\', '\__Installer\', '\Installer\', '\DirectX\',
              'vcredist', 'CrashHandler', 'CrashReport', 'crashpad', 'UnityCrashHandler', '\Support\')

$script:listStamp = [datetime]::MinValue
$script:folders = @(); $script:names = @{}
function Update-GameList {
    if (-not [IO.File]::Exists($ListPath)) { $script:folders = @(); return }
    $stamp = [IO.File]::GetLastWriteTimeUtc($ListPath)
    if ($stamp -eq $script:listStamp) { return }
    $script:listStamp = $stamp
    try {
        $rows = Import-Csv $ListPath -Encoding UTF8 | Where-Object { $_.HDR -match '^\s*(yes|y|true|1)\s*$' -and $_.InstallPath }
        $script:names = @{}
        $script:folders = @(foreach ($r in $rows) {
            $f = ($r.InstallPath -replace '/', '\').TrimEnd('\') + '\'
            $script:names[$f.ToLowerInvariant()] = $r.Name
            $f
        })
        Write-Log ("Loaded game list: {0} HDR games" -f $script:folders.Count)
    } catch { Write-Log "Could not read game list: $($_.Exception.Message)" }
}

function Get-GameName([string]$exePath) {
    foreach ($f in $script:folders) { if ($exePath.StartsWith($f, [StringComparison]::OrdinalIgnoreCase)) { return $script:names[$f.ToLowerInvariant()] } }
    return [IO.Path]::GetFileNameWithoutExtension($exePath)
}

# ---- Notifications: Windows notifications shown as "HDR Valet" (tray balloons as a fallback) ----
$AppId = 'HDRValet'
$script:toaster = $null
function Initialize-Toasts {
    try {
        $png = Join-Path $PSScriptRoot 'hdr-icon.png'
        if (-not (Test-Path $png)) {
            $ic = [HdrTrayIcon]::Make(64, [System.Drawing.Color]::FromArgb(80, 220, 100))   # same green as the app icon
            $bmp = $ic.ToBitmap(); $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); $ic.Dispose()
        }
        $key = "HKCU:\Software\Classes\AppUserModelId\$AppId"
        if (-not (Test-Path $key)) { New-Item $key -Force | Out-Null }
        Set-ItemProperty $key -Name DisplayName -Value 'HDR Valet'
        Set-ItemProperty $key -Name IconUri -Value $png
        # hdrvalet://update link, used by the "Update now" button in update notifications.
        $exe = Join-Path $PSScriptRoot 'HDRValet.exe'
        $proto = 'HKCU:\Software\Classes\hdrvalet'
        if (-not (Test-Path "$proto\shell\open\command")) { New-Item "$proto\shell\open\command" -Force | Out-Null }
        Set-Item $proto -Value 'URL:HDR Valet'
        Set-ItemProperty $proto -Name 'URL Protocol' -Value ''
        Set-Item "$proto\shell\open\command" -Value "`"$exe`" --update"
        [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
        $script:toaster = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($AppId)
    } catch { Write-Log "Notifications fall back to tray balloons: $($_.Exception.Message)" }
}
# Start menu entry "HDR Valet" to launch the app by hand (does nothing if it's already running).
function Install-StartMenuShortcut {
    try {
        $lnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'HDR Valet.lnk'
        $exe = Join-Path $PSScriptRoot 'HDRValet.exe'   # windowless launcher with the app icon, built by Build-Launcher.ps1
        if (-not (Test-Path $exe)) { return }
        $sh = New-Object -ComObject WScript.Shell
        $s = $sh.CreateShortcut($lnk)
        if ($s.TargetPath -ne $exe -or $s.Arguments -or $s.IconLocation -ne "$exe,0") {
            $s.TargetPath = $exe; $s.Arguments = ''; $s.WorkingDirectory = $PSScriptRoot
            $s.IconLocation = "$exe,0"; $s.WindowStyle = 1; $s.Description = 'Turns Windows HDR on for HDR games'
            $s.Save()
            Write-Log 'Added "HDR Valet" to the Start menu'
        }
    } catch { Write-Log "Could not add the Start menu shortcut: $($_.Exception.Message)" }
}

# $buttons: optional @(@('Button text', 'link'), ...); clicking a button opens its link.
function Send-Toast([string]$title, [string]$text, $buttons = $null) {
    if ($script:toaster) {
        try {
            $e = [System.Security.SecurityElement]
            $actions = ''
            if ($buttons) {
                $actions = '<actions>' + (($buttons | ForEach-Object {
                    "<action content='$($e::Escape($_[0]))' activationType='protocol' arguments='$($e::Escape($_[1]))'/>" }) -join '') + '</actions>'
            }
            $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
            $xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$($e::Escape($title))</text><text>$($e::Escape($text))</text></binding></visual>$actions</toast>")
            $script:toaster.Show([Windows.UI.Notifications.ToastNotification]::new($xml))
            return
        } catch { Write-Log "Notification failed: $($_.Exception.Message)" }
    }
    $script:tray.ShowBalloonTip(5000, $title, $text, [System.Windows.Forms.ToolTipIcon]::None)
}
function Show-Note([string]$title, [string]$text) { if ($script:Notifications) { Send-Toast $title $text } }

# Turns HDR on/off on every HDR-capable display that isn't already in that state; returns their names.
function Set-AllHdr([bool]$on, [switch]$Track) {
    $changed = @()
    foreach ($d in [HdrNative]::GetDisplays()) {
        if ($d.Supported -and $d.On -ne $on) {
            $rc = [HdrNative]::SetHdr($d, $on)
            if ($rc -eq 0) {
                $changed += $d.Name
                if ($Track) { $script:turnedOn[$d.Key] = $d.Name }
                Write-Log ("  HDR {0}: {1}" -f $(if ($on) { 'on' } else { 'off' }), $d.Name)
            } else { Write-Log ("  Could not turn HDR {0} for {1} (error {2})" -f $(if ($on) { 'on' } else { 'off' }), $d.Name, $rc) }
        }
    }
    $changed
}

# ---- Night light: off while a game has HDR on, back on afterwards ----
# Night light on top of HDR shifts colors. Order matters (Night light can get stuck otherwise):
#   game starts: HDR on, then if Night light is on, turn it off and remember that it was on.
#   game closes: if it was on before the game, turn Night light back on, then HDR off.
# If Night light was off before the game, it's left alone both times.
# NightLight.ps1 presses the button in Settings (Windows has no API for it); it runs as its own
# process and takes a second or two.
$script:nlPaused = $false       # this app turned Night light off
$script:nlUntil = $null         # when its schedule would have turned it off anyway
$script:nlResumeAt = $null      # when to turn it back on
$script:nlOffRetryAt = $null    # when to try turning Night light off again (it didn't take)
$script:nlOffTries = 0
function Invoke-NightLight([string]$action) {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
        $psi.Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'NightLight.ps1')`" -Action $action"
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if (-not $p.WaitForExit(25000)) { $p.Kill(); return $null }
        $line = @($p.StandardOutput.ReadToEnd() -split "`r?`n" | Where-Object { $_ -like 'RESULT|*' })[-1]
        if (-not $line) { return $null }
        $f = $line.Split('|')
        [pscustomobject]@{ Result = $f[1]; State = $f[2]; Until = $f[3] }
    } catch { $null }
}
# Call only once HDR is on: Night light reliably turns off only after HDR is on. Switching it off
# first, or while HDR is still off, can leave it stuck on (most often after waking from sleep during
# its schedule). -Force checks again even if this app already paused it, because Windows turns it
# back on by schedule after sleep.
function Suspend-NightLight([switch]$Force, [switch]$Retry) {
    $script:nlResumeAt = $null   # HDR is going on again before Night light came back: leave it off
    if (-not $Retry) { $script:nlOffRetryAt = $null; $script:nlOffTries = 0 }
    if (-not $script:PauseNightLight -or ($script:nlPaused -and -not $Force)) { return }
    if (-not @([HdrNative]::GetDisplays() | Where-Object { $_.Supported -and $_.On }).Count) { return }   # HDR first
    $r = Invoke-NightLight 'Off'
    if ($r -and $r.Result -eq 'Changed') {
        $script:nlOffRetryAt = $null
        $until = $null
        if ($r.Until) { $until = [datetime]::Parse($r.Until, [Globalization.CultureInfo]::InvariantCulture) }
        if (-not $script:nlPaused -or $until) { $script:nlUntil = $until }
        $script:nlPaused = $true
        Write-Log ('  Night light off' + $(if ($script:nlUntil) { ' (its schedule ends {0:HH:mm})' -f $script:nlUntil } else { '' }))
        Save-HdrState
    } elseif ($r -and $r.Result -eq 'Unchanged') {
        $script:nlOffRetryAt = $null
    } else {
        # Usually it didn't take because HDR was still settling: try again a few seconds later.
        if ($script:nlOffTries -lt 3) {
            $script:nlOffTries++
            $script:nlOffRetryAt = (Get-Date).AddSeconds(5 * $script:nlOffTries)
            Write-Log ("  Night light didn't turn off, trying again in {0} s" -f (5 * $script:nlOffTries))
        } else {
            $script:nlOffRetryAt = $null
            Write-Log '  Could not turn Night light off (Settings page not found or it stayed on)'
        }
    }
}
# Before HDR goes off: turns Night light back on, but only if it was on before the game (this app
# turned it off) and its schedule hasn't ended since.
function Resume-NightLight {
    $script:nlOffRetryAt = $null
    if (-not $script:nlPaused) { return }
    $script:nlResumeAt = $null
    $until = $script:nlUntil
    $script:nlPaused = $false; $script:nlUntil = $null
    Save-HdrState
    if ($until -and (Get-Date) -ge $until) { Write-Log '  Night light left off: its schedule ended during the game'; return }
    $r = Invoke-NightLight 'On'
    Write-Log $(if ($r -and $r.Result -ne 'Failed') { '  Night light back on' } else { '  Could not turn Night light back on' })
}
function Update-NightLight {   # every tick
    if ($script:nlOffRetryAt -and (Get-Date) -ge $script:nlOffRetryAt) {
        $script:nlOffRetryAt = $null
        if (($script:activeGame -or $script:turnedOn.Count -or $script:calStart) -and $script:nlOffTries) { Suspend-NightLight -Force -Retry }
    }
    if (-not $script:nlResumeAt -or (Get-Date) -lt $script:nlResumeAt) { return }
    $script:nlResumeAt = $null
    if (-not $script:nlPaused -or $script:activeGame) { return }
    $until = $script:nlUntil
    $script:nlPaused = $false; $script:nlUntil = $null
    Save-HdrState
    if ($until -and (Get-Date) -ge $until) { Write-Log 'Night light left off: its schedule ended during the game'; return }
    $r = Invoke-NightLight 'On'
    Write-Log $(if ($r -and $r.Result -ne 'Failed') { 'Night light back on' } else { 'Could not turn Night light back on' })
}

# ---- Waking from sleep ----
# Windows can drop HDR during sleep, and Night light's schedule turns it back on when the PC wakes.
# If a game still has HDR on, put HDR back on first, then turn Night light off again if it was on
# before the game (that order is the only one that works). Nothing happens without a game. Waits a few seconds after waking for the displays to come back.
$script:lastTick = Get-Date
$script:wakeCheckAt = $null
function Update-Wake {   # every tick
    $now = Get-Date
    $gap = ($now - $script:lastTick).TotalSeconds
    $script:lastTick = $now
    if ($gap -ge 30) {   # the timer ticks every second; a long gap means the PC was asleep
        Write-Log ("Woke from sleep (asleep about {0:N0} min)" -f ($gap / 60))
        $script:wakeCheckAt = $now.AddSeconds(10)
    }
    if (-not $script:wakeCheckAt -or $now -lt $script:wakeCheckAt) { return }
    $script:wakeCheckAt = $null
    if ($script:paused -or -not ($script:activeGame -or $script:turnedOn.Count)) { return }
    foreach ($d in [HdrNative]::GetDisplays()) {
        if ($script:turnedOn.ContainsKey($d.Key) -and $d.Supported -and -not $d.On) {
            $rc = [HdrNative]::SetHdr($d, $true)
            Write-Log $(if ($rc -eq 0) { "  HDR back on after sleep: $($d.Name)" } else { "  Could not turn HDR back on for $($d.Name) (error $rc)" })
        }
    }
    # After HDR: if Night light was on before the game, its schedule may have turned it back on.
    if ($script:nlPaused) { Suspend-NightLight -Force }
}

# Remembers which displays this app switched to HDR (and whether it paused Night light), so a
# restarted copy can still switch them back.
$StatePath = Join-Path $PSScriptRoot 'state.json'
function Save-HdrState {
    try {
        if ($script:turnedOn.Count -or $script:nlPaused) {
            @{ TurnedOn = @($script:turnedOn.Keys); Names = @($script:turnedOn.Values); Game = $script:activeGame
               NightLightPaused = $script:nlPaused; NightLightUntil = $(if ($script:nlUntil) { $script:nlUntil.ToString('s') } else { '' }) } |
                ConvertTo-Json | Set-Content $StatePath -Encoding UTF8
        } elseif (Test-Path $StatePath) { Remove-Item $StatePath -Force }
    } catch { }
}
function Restore-HdrState {
    try {
        if (-not (Test-Path $StatePath)) { return }
        $s = Get-Content $StatePath -Raw | ConvertFrom-Json
        $k = @($s.TurnedOn); $n = @($s.Names)
        for ($i = 0; $i -lt $k.Count; $i++) { $script:turnedOn[[string]$k[$i]] = [string]$n[$i] }
        if ($k.Count) { Write-Log "Remembered: HDR was switched on for $($s.Game)" }
        if ($s.PSObject.Properties['NightLightPaused'] -and $s.NightLightPaused) {
            $script:nlPaused = $true
            if ($s.NightLightUntil) { $script:nlUntil = [datetime]::Parse($s.NightLightUntil, [Globalization.CultureInfo]::InvariantCulture) }
            Write-Log 'Remembered: Night light was paused'
        }
    } catch { }
}

# Switches back to SDR the displays this app turned HDR on for.
# Windows HDR Calibration needs HDR on. Turn it on while the app is open, and back off when it closes.
$script:calHdr = @{}
$script:calStart = $null
function Start-HdrCalibration {
    if (-not (Get-AppxPackage -Name 'MicrosoftCorporationII.WindowsHDRCalibration' -ErrorAction SilentlyContinue)) {
        Start-Process "ms-windows-store://pdp/?PFN=$HdrCalibrationPfn"; return
    }
    foreach ($d in [HdrNative]::GetDisplays()) {
        if ($d.Supported -and -not $d.On -and [HdrNative]::SetHdr($d, $true) -eq 0) {
            $script:calHdr[$d.Key] = $d.Name; Write-Log "  HDR on for calibration: $($d.Name)"
        }
    }
    Suspend-NightLight   # it would skew the calibration
    $script:calStart = Get-Date
    Start-Process "shell:AppsFolder\$HdrCalibrationPfn!App"
    Write-Log 'Opened Windows HDR Calibration'
}
function Update-Calibration {   # every tick
    if (-not $script:calStart) { return }
    if (((Get-Date) - $script:calStart).TotalSeconds -lt 15 -or (Get-Process WindowsHDRCalibration -ErrorAction SilentlyContinue)) { return }
    $script:calStart = $null
    Write-Log 'Windows HDR Calibration closed'
    if ($script:activeGame) {
        foreach ($k in $script:calHdr.Keys) { $script:turnedOn[$k] = $script:calHdr[$k] }   # off when the game closes
        Save-HdrState
    } else {
        Resume-NightLight   # before HDR goes off
        foreach ($d in [HdrNative]::GetDisplays()) {
            if ($script:calHdr.ContainsKey($d.Key) -and $d.On -and [HdrNative]::SetHdr($d, $false) -eq 0) { Write-Log "  HDR off: $($d.Name)" }
        }
    }
    $script:calHdr = @{}
    # Show the new calibration in the info window if it's open.
    if ($script:hiForm -and -not $script:hiForm.IsDisposed) { $script:hiForm.Close(); Show-HdrInfoWindow }
}

function Restore-Sdr([string]$closed) {
    Resume-NightLight   # before HDR goes off
    $changed = @()
    foreach ($d in [HdrNative]::GetDisplays()) {
        if ($script:turnedOn.ContainsKey($d.Key) -and $d.On) {
            $rc = [HdrNative]::SetHdr($d, $false)
            if ($rc -eq 0) { $changed += $d.Name; Write-Log "  HDR off: $($d.Name)" }
            else { Write-Log "  Could not turn HDR off for $($d.Name) (error $rc)" }
        }
    }
    $script:turnedOn = @{}
    Save-HdrState
    if ($changed.Count) { Show-Note 'HDR Off' $(if ($closed) { "$closed closed" } else { 'Game closed' }) }
}

# ---- Tray icon ----
$script:iconKey = ''
$script:icons = @{}
function Update-Icons {
    # Light/dark taskbar and icon size rarely change: check every 10 seconds, not every second.
    if ($script:iconKey -and $script:iconCheck -and ((Get-Date) - $script:iconCheck).TotalSeconds -lt 10) { return }
    $script:iconCheck = Get-Date
    $light = $false
    try { $light = [Microsoft.Win32.Registry]::GetValue('HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'SystemUsesLightTheme', 0) -eq 1 } catch { }
    $size = [System.Windows.Forms.SystemInformation]::SmallIconSize.Width
    $key = "$light/$size"
    if ($key -eq $script:iconKey) { return }
    $script:iconKey = $key
    foreach ($i in $script:icons.Values) { $i.Dispose() }
    # Traffic light: green = HDR on, amber = paused, red = HDR off (darker shades on a light taskbar).
    $C = { param($r, $g, $b) [System.Drawing.Color]::FromArgb($r, $g, $b) }
    $on     = if ($light) { & $C 16 150 60 }  else { & $C 80 220 100 }
    $paused = if ($light) { & $C 200 120 0 }  else { & $C 255 176 0 }
    $off    = if ($light) { & $C 205 40 40 }  else { & $C 255 85 85 }
    $script:icons = @{
        off    = [HdrTrayIcon]::Make($size, $off)
        on     = [HdrTrayIcon]::Make($size, $on)
        paused = [HdrTrayIcon]::Make($size, $paused)
    }
    $script:shownState = ''
}

$script:paused = $false
$script:hdrOn = $false
$script:turnedOn = @{}
$script:activeGame = $null
$script:gamePids = New-Object 'System.Collections.Generic.HashSet[uint32]'   # the running game's processes
$script:lastNewPid = [datetime]::MinValue; $script:hadWindow = $false; $script:noWindowSince = $null
$script:closingPids = $null   # a game whose window closed, still exiting
$script:lastSeen = [datetime]::MinValue
$script:gameStart = [datetime]::MinValue
$script:shownState = ''
$script:scanProc = $null

function Get-StatusText {
    if ($script:paused) { return 'HDR Valet: paused' }
    if ($script:activeGame) { return "HDR On: $($script:activeGame)" }
    if ($script:hdrOn) { return 'HDR On' }
    return ('HDR Off - watching {0} games' -f $script:folders.Count)
}

function Update-Tray {
    $state = if ($script:paused) { 'paused' } elseif ($script:hdrOn) { 'on' } else { 'off' }
    $text = Get-StatusText
    if ($text.Length -gt 63) { $text = $text.Substring(0, 60) + '...' }
    if ($state -ne $script:shownState) { $script:tray.Icon = $script:icons[$state]; $script:shownState = $state }
    if ($script:tray.Text -ne $text) { $script:tray.Text = $text }
}

$script:tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip

$miStatus = $menu.Items.Add('')
$miStatus.Enabled = $false
$miUpdate = $menu.Items.Add('')          # "Update to v1.2.0...": only shown when an update is available
$miUpdate.Visible = $false
$miUpdate.Font = New-Object System.Drawing.Font($menu.Font, [System.Drawing.FontStyle]::Bold)
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$miPause  = $menu.Items.Add('Pause auto-switching HDR')
$miPause.ToolTipText = 'Stop switching HDR for games. Night light is left alone too, since it only changes with HDR.'
$miNight  = $menu.Items.Add('Pause auto Night light')
$miNight.ToolTipText = 'Leave Windows Night light alone during HDR games (for example late at night). Remembered.'
$miToggle = $menu.Items.Add('Turn HDR on now')
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$miEdit   = $menu.Items.Add('Edit game list')
$miInfo   = $menu.Items.Add('HDR display info')
$miScan   = $menu.Items.Add('Scan for new games')
$miLib    = $menu.Items.Add('Update HDR library now')
$miCheck  = $menu.Items.Add('Check for updates')
$miLog    = $menu.Items.Add('Open log')
$miNotify = $menu.Items.Add('Show notifications')
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$miExit   = $menu.Items.Add('Exit')

$menu.add_Opening({
    $script:hdrOn = @([HdrNative]::GetDisplays() | Where-Object { $_.Supported -and $_.On }).Count -gt 0
    $miStatus.Text = Get-StatusText
    $miPause.Text = if ($script:paused) { 'Resume auto-switching HDR' } else { 'Pause auto-switching HDR' }
    $miNight.Text = if ($script:PauseNightLight) { 'Pause auto Night light' } else { 'Resume auto Night light' }
    $miToggle.Text = if ($script:hdrOn) { 'Turn HDR off now' } else { 'Turn HDR on now' }
    $miNotify.Checked = $script:Notifications
    $miScan.Enabled = -not $script:scanProc
    $miLib.Enabled = -not $script:libProc
    $miLib.ToolTipText = 'HDR game list from PCGamingWiki (CC BY-NC-SA 3.0). Last updated ' + (Get-LibraryAge)
    $miCheck.Enabled = -not $script:updProc
    $miCheck.ToolTipText = "You have HDR Valet v$AppVersion"
    Update-Tray
})

$miPause.add_Click({
    $script:paused = -not $script:paused
    Write-Log $(if ($script:paused) { 'Paused' } else { 'Resumed' })
    Update-Tray
})

$miToggle.add_Click({
    try {
        if ($script:hdrOn) {
            Write-Log 'Manual: HDR off'
            Resume-NightLight   # before HDR goes off
            [void](Set-AllHdr $false)
            $script:turnedOn = @{}
            Save-HdrState
        } else {
            Write-Log 'Manual: HDR on'
            [void](Set-AllHdr $true)
            Suspend-NightLight
        }
        $script:hdrOn = -not $script:hdrOn
        Update-Tray
    } catch { Write-Log "Error: $($_.Exception.Message)" }
})

. (Join-Path $PSScriptRoot 'GameListWindow.ps1')
. (Join-Path $PSScriptRoot 'HdrInfo.ps1')
$miInfo.ToolTipText = 'Your HDR monitor''s brightness, and what to set in games'
$miInfo.add_Click({ try { Show-HdrInfoWindow } catch { Write-Log "Could not open HDR display info: $($_.Exception.Message)" } })
$miEdit.add_Click({ try { Show-GameListWindow } catch { Write-Log "Could not open the game list: $($_.Exception.Message)" } })
$miLog.add_Click({ if (Test-Path $LogPath) { Start-Process notepad.exe -ArgumentList "`"$LogPath`"" } })
$miNotify.add_Click({ $script:Notifications = -not $script:Notifications; Save-Settings })
$miNight.add_Click({
    $script:PauseNightLight = -not $script:PauseNightLight   # (the setting means "turn Night light off during HDR")
    Write-Log $(if ($script:PauseNightLight) { 'Resumed auto Night light' } else { 'Paused auto Night light' })
    Save-Settings
})

# ---- Game scanning: by hand, at start-up, after installs, and every AutoScanMinutes ----
$AutoScanMinutes = 60   # installs are noticed within seconds anyway; this is just a safety net
$script:scanManual = $false
$script:lastScan = [datetime]::MinValue
$script:scanDue = [datetime]::MinValue      # a change was seen; scan once things settle
$script:watchStamps = ''
$script:lastWatchCheck = [datetime]::MinValue

function Start-Scan([bool]$manual) {
    if ($script:scanProc) { if ($manual) { $script:scanManual = $true }; return }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'Scan-Games.ps1')`" -ListPath `"$ListPath`""
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
        $script:scanProc = [System.Diagnostics.Process]::Start($psi)
        $script:scanManual = $manual
        $script:lastScan = Get-Date
        $script:scanDue = [datetime]::MinValue
        if ($manual) { Write-Log 'Scanning for new games' }
    } catch { Write-Log "Scan failed to start: $($_.Exception.Message)" }
}

# Folders and files that change when a game is installed or removed.
function Get-WatchPaths {
    $items = New-Object System.Collections.Generic.List[string]
    try {
        $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
        if ($steam) {
            $items.Add((Join-Path ($steam -replace '/', '\') 'steamapps'))
            $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
            if (Test-Path $vdf) { [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"') | ForEach-Object { $items.Add((Join-Path ($_.Groups[1].Value -replace '\\\\', '\') 'steamapps')) } }
        }
    } catch { }
    $items.Add('C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests')
    $items.Add((Join-Path $env:APPDATA 'heroic\legendaryConfig\legendary\installed.json'))
    $items.Add((Join-Path $env:APPDATA 'heroic\gog_store\installed.json'))
    $items.Add((Join-Path $env:APPDATA 'heroic\nile_config\nile\installed.json'))
    $items.Add((Join-Path $env:APPDATA 'itch\apps'))
    foreach ($d in [IO.DriveInfo]::GetDrives()) { if ($d.DriveType -eq 'Fixed' -and $d.IsReady) { $items.Add((Join-Path $d.RootDirectory.FullName 'XboxGames')) } }
    @($items | Sort-Object -Unique)
}

# Last-change times of those folders and files. The list itself is worked out every 5 minutes;
# the times are read with plain .NET calls, which is cheap enough to do every 5 seconds.
$script:watchPaths = $null
$script:watchPathsAt = [datetime]::MinValue
function Get-WatchStamps {
    if (-not $script:watchPaths -or ((Get-Date) - $script:watchPathsAt).TotalMinutes -ge 5) {
        $script:watchPaths = @(Get-WatchPaths); $script:watchPathsAt = Get-Date
    }
    $sb = New-Object System.Text.StringBuilder
    foreach ($p in $script:watchPaths) {
        if ([IO.Directory]::Exists($p)) { [void]$sb.Append($p).Append('=').Append([IO.Directory]::GetLastWriteTimeUtc($p).Ticks).Append(';') }
        elseif ([IO.File]::Exists($p)) { [void]$sb.Append($p).Append('=').Append([IO.File]::GetLastWriteTimeUtc($p).Ticks).Append(';') }
    }
    $sb.ToString()
}

function Complete-Scan {
    $out = $script:scanProc.StandardOutput.ReadToEnd().Trim()
    $script:scanProc.Dispose(); $script:scanProc = $null
    $script:nextTrim = (Get-Date).AddSeconds(5)
    if ($out -match 'LIST_CHANGED') { Start-Scan $script:scanManual; return }   # list was edited mid-scan: scan again
    $lines = @($out -split "`r?`n")
    $summary = $lines | Where-Object { $_ -match 'games in list' } | Select-Object -First 1
    $addedLine = $lines | Where-Object { $_ -like 'HDR_ADDED:*' } | Select-Object -First 1
    $hdrNew = @(); if ($addedLine) { $hdrNew = @(($addedLine -replace '^HDR_ADDED:\s*', '') -split '\|' | Where-Object { $_ }) }
    $m = [regex]::Match([string]$summary, '\((\d+) new')
    $newCount = if ($m.Success) { [int]$m.Groups[1].Value } else { 0 }
    if ($script:scanManual -or $newCount -gt 0 -or $hdrNew.Count) { Write-Log "Scan: $summary" }
    if ($hdrNew.Count) {
        Write-Log ("  HDR turned on for: " + ($hdrNew -join ', '))
        $text = if ($hdrNew.Count -eq 1) { "$($hdrNew[0]) supports HDR and will switch automatically." } else { "$($hdrNew.Count) games support HDR and will switch automatically: " + ($hdrNew -join ', ') }
        if ($script:scanManual -or $script:Notifications) { Send-Toast 'New HDR game found' $text }
    } elseif ($script:scanManual) {
        $text = if ($newCount -gt 0) { "$newCount new games found. None of them have native HDR." } else { 'No new games found.' }
        Send-Toast 'Game scan finished' $text
    }
    $script:scanManual = $false
}

$miScan.add_Click({ Start-Scan $true })

# ---- HDR library: refreshed online every LibraryDays (never mid-game), then games are rescanned ----
$LibraryDays = 7
$LibraryPath = Join-Path $PSScriptRoot 'hdr-library.csv'
$script:libProc = $null
$script:libManual = $false
$script:libRetryAt = [datetime]::MinValue

function Get-LibraryUpdated { if (Test-Path $LibraryPath) { (Get-Item $LibraryPath).LastWriteTime } else { [datetime]::MinValue } }
function Get-LibraryAge {
    $u = Get-LibraryUpdated
    if ($u -eq [datetime]::MinValue) { return 'never' }
    $days = [int]((Get-Date) - $u).TotalDays
    if ($days -le 0) { 'today' } elseif ($days -eq 1) { 'yesterday' } else { "$days days ago" }
}

function Start-LibraryUpdate([bool]$manual) {
    if ($script:libProc) { return }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'Update-Library.ps1')`" -LibraryPath `"$LibraryPath`""
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
        $script:libProc = [System.Diagnostics.Process]::Start($psi)
        $script:libManual = $manual
        Write-Log 'Updating HDR library'
    } catch { Write-Log "Library update failed to start: $($_.Exception.Message)" }
}

function Complete-LibraryUpdate {
    $out = $script:libProc.StandardOutput.ReadToEnd().Trim()
    $script:libProc.Dispose(); $script:libProc = $null
    $line = @($out -split "`r?`n" | Where-Object { $_ -like 'LIBRARY*' }) | Select-Object -Last 1
    if ($line -like 'LIBRARY:*') {
        Write-Log "  $line"
        $script:libRetryAt = [datetime]::MinValue
        if ($script:libManual) { Send-Toast 'HDR library updated' (($line -replace '^LIBRARY:\s*', '') + '. Checking your games now.') }
        Start-Scan $script:libManual
    } else {
        $why = if ($line) { $line -replace '^LIBRARY_FAILED:\s*', '' } else { 'no result' }
        Write-Log "  Library update failed: $why"
        $script:libRetryAt = (Get-Date).AddHours(6)
        if ($script:libManual) { Send-Toast 'HDR library update failed' "$why. It will try again later." }
    }
    $script:libManual = $false
}

$miLib.add_Click({ Start-LibraryUpdate $true })

# ---- App updates: ask GitHub once a day whether there's a newer release (nothing is downloaded) ----
$script:updProc = $null
$script:updManual = $false
$script:nextUpdateCheck = (Get-Date).AddMinutes(2)
function Start-UpdateCheck([bool]$manual) {
    if ($script:updProc) { return }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'Check-Update.ps1')`" -CurrentVersion $AppVersion -Repo $UpdateRepo"
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
        $script:updProc = [System.Diagnostics.Process]::Start($psi)
        $script:updManual = $manual
    } catch { Write-Log "Update check failed to start: $($_.Exception.Message)" }
}
function Complete-UpdateCheck {
    $out = $script:updProc.StandardOutput.ReadToEnd().Trim()
    $script:updProc.Dispose(); $script:updProc = $null
    $line = @($out -split "`r?`n" | Where-Object { $_ -match '^(UPDATE|UP_TO_DATE)' }) | Select-Object -Last 1
    if ($line -like 'UPDATE: *') {
        $v, $page = ($line -replace '^UPDATE:\s*', '') -split '\|', 2
        $script:nextUpdateCheck = (Get-Date).AddDays(1)
        $miUpdate.Text = "Update to v$v..."; $miUpdate.ToolTipText = "You have v$AppVersion. Downloads and installs v$v from GitHub."
        $miUpdate.Visible = $true
        # Tell you once per new version (the menu item stays until you update), or whenever you ask.
        if ($script:updManual -or ($v -ne $script:NotifiedVersion -and $script:Notifications)) {
            Write-Log "Update available: v$v (you have v$AppVersion)"
            Send-Toast "HDR Valet $v is available" "You have v$AppVersion. Update now, or later from the HDR tray menu." @(
                @('Update now', 'hdrvalet://update'), @("What's new", $page))
            $script:NotifiedVersion = $v; Save-Settings
        }
    } elseif ($line -like 'UP_TO_DATE:*') {
        $script:nextUpdateCheck = (Get-Date).AddDays(1)
        $miUpdate.Visible = $false
        if ($script:updManual) { Send-Toast 'HDR Valet is up to date' "You have the latest version, v$AppVersion." }
    } else {
        $why = if ($out) { ($out -split "`r?`n")[-1] -replace '^UPDATE_FAILED:\s*', '' } else { 'no result' }
        $script:nextUpdateCheck = (Get-Date).AddHours(6)
        if ($script:updManual) { Send-Toast "Couldn't check for updates" "$why. It will try again later." }
    }
    $script:updManual = $false
}
$miCheck.add_Click({ Start-UpdateCheck $true })
$miUpdate.add_Click({
    try {
        Write-Log 'Update started from the tray menu'
        Start-Process (Join-Path $PSScriptRoot 'HDRValet.exe') -ArgumentList '--update'
    } catch { Write-Log "Could not start the update: $($_.Exception.Message)" }
})

$miExit.add_Click({
    Write-Log 'Exited from tray menu'
    try { Set-Content $ExitFlag (Get-Date -Format o) } catch { }
    $script:timer.Stop()
    $script:tray.Visible = $false
    [System.Windows.Forms.Application]::Exit()
})

$script:tray.ContextMenuStrip = $menu
$script:tray.add_MouseClick({ param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $mi = [System.Windows.Forms.NotifyIcon].GetMethod('ShowContextMenu', [System.Reflection.BindingFlags]'Instance,NonPublic'); $mi.Invoke($script:tray, $null) } })

Update-GameList
Update-Icons
$script:hdrOn = @([HdrNative]::GetDisplays() | Where-Object { $_.Supported -and $_.On }).Count -gt 0
Update-Tray
$script:tray.Visible = $true
Initialize-Toasts
Restore-HdrState
if ($script:nlPaused) { $script:nlResumeAt = (Get-Date).AddSeconds(15) }   # unless a game is still running then
Install-StartMenuShortcut
$script:startedAt = Get-Date
Write-Log 'Watcher started'
[HdrWatchdog]::Start($LogPath, 90)

# ---- Main loop (runs on the UI thread every PollSeconds) ----
$script:timer = New-Object System.Windows.Forms.Timer
$script:timer.Interval = [int]($PollSeconds * 1000)
$script:timer.add_Tick({
    $tickStart = Get-Date
    [HdrWatchdog]::Beat()
    try {
        # Give unused memory back to Windows: 30 s after start-up, after scans, then every 10 minutes.
        if (-not $script:nextTrim) { $script:nextTrim = $script:startedAt.AddSeconds(30) }
        if ($tickStart -ge $script:nextTrim -and -not $script:scanProc -and -not $script:libProc) {
            [HdrNative]::TrimMemory(); $script:nextTrim = $tickStart.AddMinutes(10)
        }
        Update-GameList
        Update-Icons

        if ($script:scanProc -and $script:scanProc.HasExited) { Complete-Scan }
        Sync-GameListWindow
        Sync-HdrInfoWindow
        Update-Wake
        Update-Calibration
        Update-NightLight
        if ($script:libProc -and $script:libProc.HasExited) { Complete-LibraryUpdate }
        if ($script:updProc -and $script:updProc.HasExited) { Complete-UpdateCheck }
        if (-not $script:updProc -and -not $script:activeGame -and (Get-Date) -ge $script:nextUpdateCheck) { Start-UpdateCheck $false }   # never mid-game
        if (-not $script:libProc -and -not $script:scanProc -and -not $script:activeGame -and
            ((Get-Date) - (Get-LibraryUpdated)).TotalDays -ge $LibraryDays -and (Get-Date) -ge $script:libRetryAt) {
            Start-LibraryUpdate $false
        }

        # Notice installs: check the launcher folders every 5 s; scan 20 s after a change
        # (at most once a minute while a download keeps changing them), plus every AutoScanMinutes.
        $now = Get-Date
        if (($now - $script:lastWatchCheck).TotalSeconds -ge 5) {
            $script:lastWatchCheck = $now
            $stamps = Get-WatchStamps
            if ($script:watchStamps -and $stamps -ne $script:watchStamps -and $script:scanDue -eq [datetime]::MinValue) { $script:scanDue = $now.AddSeconds(20) }
            $script:watchStamps = $stamps
        }
        if (-not $script:scanProc -and -not $script:activeGame -and (
                ($script:scanDue -ne [datetime]::MinValue -and $now -ge $script:scanDue -and ($now - $script:lastScan).TotalSeconds -ge 60) -or
                ($now - $script:lastScan).TotalMinutes -ge $AutoScanMinutes)) {
            Start-Scan $false
        }

        if (-not $script:paused) {
            $hit = [HdrNative]::FindProcessUnder([string[]]$script:folders, [string[]]$Excludes)
            $pids = [HdrNative]::HitPids
            if ($script:closingPids) {
                # A game whose window closed is still finishing in the background: it isn't a new game,
                # unless a new process starts or its window comes back.
                if (-not $hit) { $script:closingPids = $null }
                elseif (@($pids | Where-Object { $script:closingPids -notcontains $_ }).Count -or [HdrNative]::HasWindow($pids)) { $script:closingPids = $null }
                else { $hit = $null }
            }
            if ($hit) {
                $script:lastSeen = Get-Date
                if ($script:activeGame) {
                    # Switch HDR off as soon as the game's window closes, instead of waiting for its process to
                    # end (that can take several seconds, with the desktop showing in HDR meanwhile). Not while
                    # a launcher hands over to the game: only after the game had a window, ran LauncherSeconds,
                    # and no new process started in the last 10 seconds. A minimized game still has a window.
                    foreach ($p in $pids) { if (-not $script:gamePids.Contains($p)) { [void]$script:gamePids.Add($p); $script:lastNewPid = Get-Date } }
                    if ([HdrNative]::HasWindow($pids)) { $script:hadWindow = $true; $script:noWindowSince = $null }
                    elseif (-not $script:noWindowSince) { $script:noWindowSince = Get-Date }
                    elseif ($script:hadWindow -and ((Get-Date) - $script:noWindowSince).TotalSeconds -ge 0.9 -and
                            ((Get-Date) - $script:gameStart).TotalSeconds -ge $LauncherSeconds -and ((Get-Date) - $script:lastNewPid).TotalSeconds -ge 10) {
                        Write-Log "Game window closed: $($script:activeGame) (switching HDR off while it finishes)"
                        $closed = $script:activeGame
                        $script:activeGame = $null
                        $script:closingPids = $pids
                        Restore-Sdr $closed
                    }
                } else {
                    $script:activeGame = Get-GameName $hit
                    $script:gameStart = Get-Date
                    $script:gamePids = New-Object 'System.Collections.Generic.HashSet[uint32]'
                    foreach ($p in $pids) { [void]$script:gamePids.Add($p) }
                    $script:lastNewPid = Get-Date; $script:hadWindow = $false; $script:noWindowSince = $null
                    if (((Get-Date) - $script:startedAt).TotalSeconds -lt 15) {
                        # The app (re)started while the game was already running. Don't switch HDR in the
                        # middle of a game; if HDR is on, it's for this game, so switch it off when it closes.
                        Write-Log "Game already running: $($script:activeGame) ($hit)"
                        foreach ($d in [HdrNative]::GetDisplays()) { if ($d.Supported -and $d.On) { $script:turnedOn[$d.Key] = $d.Name } }
                        Save-HdrState
                    } else {
                        Write-Log "Game started: $($script:activeGame) ($hit)"
                        $changed = @(Set-AllHdr $true -Track)
                        Suspend-NightLight   # while the screen is black from the switch
                        # HDR that was already on is left alone now, but turned off with the rest when
                        # the game closes (Windows desktop HDR isn't wanted outside games).
                        foreach ($d in [HdrNative]::GetDisplays()) {
                            if ($d.Supported -and $d.On -and -not $script:turnedOn.ContainsKey($d.Key)) {
                                $script:turnedOn[$d.Key] = $d.Name
                                Write-Log "  HDR was already on: $($d.Name) (will turn off when the game closes)"
                            }
                        }
                        Save-HdrState
                        if ($changed.Count) { Show-Note 'HDR On' "$($script:activeGame) started" }
                    }
                }
            } elseif ($script:activeGame -and (
                        ($script:lastSeen - $script:gameStart).TotalSeconds -ge $LauncherSeconds -or
                        ((Get-Date) - $script:lastSeen).TotalSeconds -ge $OffDelaySeconds)) {
                Write-Log "Game closed: $($script:activeGame)"
                $closed = $script:activeGame
                $script:activeGame = $null
                Restore-Sdr $closed
            } elseif (-not $script:activeGame -and $script:turnedOn.Count) {
                # HDR was switched on for a game that closed while the app wasn't running.
                Write-Log 'A game closed while HDR Valet was not running'
                Restore-Sdr ''
            }
        }

        $script:hdrOn = @([HdrNative]::GetDisplays() | Where-Object { $_.Supported -and $_.On }).Count -gt 0
        Update-Tray
    } catch { Write-Log "Error: $($_.Exception.Message)" }
    $took = ((Get-Date) - $tickStart).TotalSeconds
    if ($took -ge 3) { Write-Log ("Slow check: {0:N1} s (game: {1}, scanning: {2})" -f $took, $script:activeGame, [bool]$script:scanProc) }
})
$script:lastTick = Get-Date   # so start-up time isn't taken for sleep
$script:timer.Start()

try { [System.Windows.Forms.Application]::Run() }
finally {
    $script:tray.Visible = $false
    $script:tray.Dispose()
    $mutex.ReleaseMutex()
}
