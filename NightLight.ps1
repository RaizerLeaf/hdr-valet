# Turns Windows Night light on or off, for pausing it while HDR is on for a game.
# Night light on top of HDR shifts colors badly, and switching HDR on while Night light is on can leave
# Night light stuck. Windows has no API for Night light, and recent builds no longer keep its on/off
# state in the registry, so this presses the Night light button in the Settings app through UI
# Automation, the same as clicking it. Controls are found by their IDs, which don't change with the
# display language. If Settings changes and the button can't be found, Night light is left alone.
# Watch-Hdr.ps1 runs this as its own process, so the tray app never waits on UI Automation itself.
#
#   -Action Off|On|Get
# Prints one line: RESULT|<Changed, Unchanged or Failed>|<On or Off: the state now>|<schedule end>
# The schedule end (ISO time, or empty) is when Night light's schedule would next turn it off, read
# from the Settings page ("On until 7:00 AM") just before turning it off.
param([ValidateSet('Off', 'On', 'Get')][string]$Action = 'Get')

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class NlWindow {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
'@
$AE = [Windows.Automation.AutomationElement]
$IdPrefix = 'SystemSettings_Display_BlueLight_ManualToggle'   # ...Off_Button while on, ...On_Button while off

# Settings windows open now (UWP apps sit inside an ApplicationFrameWindow).
function Get-SettingsFrames {
    $frames = $AE::RootElement.FindAll([Windows.Automation.TreeScope]::Children,
        (New-Object Windows.Automation.PropertyCondition($AE::ClassNameProperty, 'ApplicationFrameWindow')))
    foreach ($f in $frames) {
        $core = $f.FindFirst([Windows.Automation.TreeScope]::Children,
            (New-Object Windows.Automation.PropertyCondition($AE::ClassNameProperty, 'Windows.UI.Core.CoreWindow')))
        if ($core -and (Get-Process -Id $core.Current.ProcessId -ErrorAction SilentlyContinue).ProcessName -eq 'SystemSettings') { $f }
    }
}

# The Night light button in an open Settings window, or $null.
function Find-Page {
    $btn = New-Object Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
    foreach ($f in @(Get-SettingsFrames)) {
        foreach ($b in $f.FindAll([Windows.Automation.TreeScope]::Descendants, $btn)) {
            if ($b.Current.AutomationId -like "$IdPrefix*") {
                $m = $f.FindFirst([Windows.Automation.TreeScope]::Descendants, (New-Object Windows.Automation.PropertyCondition($AE::AutomationIdProperty, 'Message')))
                return [pscustomobject]@{ Button = $b; On = $b.Current.AutomationId -like '*Off_Button'; Message = $(if ($m) { $m.Current.Name } else { '' }) }
            }
        }
    }
    $null
}

# "On until 7:00 AM" -> the next 7:00 AM. $null when there's no time (no schedule) or it can't be read.
function Get-ScheduleEnd([string]$msg) {
    $msg = $msg -replace ("[{0}{1}{2}-{3}]" -f [char]0x200E, [char]0x200F, [char]0x202A, [char]0x202E), ''   # direction marks around times
    $m = [regex]::Match($msg, '\d{1,2}[:.]\d{2}(\s*[^\s\d,.]{1,5}\.?)?')
    if (-not $m.Success) { return $null }
    $t = [datetime]::MinValue
    foreach ($s in $m.Value, ($m.Value -split '\s')[0]) {   # "7:00 AM", then "7:00" if the suffix isn't AM/PM
        if ($s -and [datetime]::TryParse($s, [Globalization.CultureInfo]::CurrentCulture, [Globalization.DateTimeStyles]::NoCurrentDateDefault, [ref]$t)) {
            $end = (Get-Date).Date.Add($t.TimeOfDay)
            if ($end -le (Get-Date)) { $end = $end.AddDays(1) }
            return $end
        }
    }
    $null
}

$fg = [NlWindow]::GetForegroundWindow()
$hadSettings = @(Get-SettingsFrames).Count -gt 0
$result = 'Failed'; $state = ''; $until = ''
try {
    Start-Process 'ms-settings:nightlight'
    $page = $null; $deadline = (Get-Date).AddSeconds(10)
    while (-not $page -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 250; $page = Find-Page }
    if ($page) {
        $state = if ($page.On) { 'On' } else { 'Off' }
        if ($Action -eq 'Get' -or ($Action -eq 'On') -eq $page.On) { $result = 'Unchanged' }
        else {
            if ($Action -eq 'Off') { $e = Get-ScheduleEnd $page.Message; if ($e) { $until = $e.ToString('s') } }
            $page.Button.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
            $want = $Action -eq 'On'; $deadline = (Get-Date).AddSeconds(5)
            do { Start-Sleep -Milliseconds 250; $now = Find-Page } while ((-not $now -or $now.On -ne $want) -and (Get-Date) -lt $deadline)
            if ($now -and $now.On -eq $want) { $result = 'Changed'; $state = $Action }
        }
    }
} catch { }
finally {
    # Close Settings again unless it was already open, and give the game (or whatever was in front) focus back.
    if (-not $hadSettings) { foreach ($f in @(Get-SettingsFrames)) { try { $f.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close() } catch { } } }
    if ($fg -ne [IntPtr]::Zero) { [void][NlWindow]::SetForegroundWindow($fg) }
}
"RESULT|$result|$state|$until"
