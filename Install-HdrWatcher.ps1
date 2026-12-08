# Registers the HDR watcher to start (hidden) when you log in, and starts it now.
#   Install:    powershell -ExecutionPolicy Bypass -File Install-HdrWatcher.ps1
#   Uninstall:  powershell -ExecutionPolicy Bypass -File Install-HdrWatcher.ps1 -Uninstall
param([switch]$Uninstall)

$TaskName = 'HDR Valet'
$Launcher = Join-Path $PSScriptRoot 'HDRValet.exe'

# Removes what the app left behind under its old name, HDR Auto Switch.
function Remove-OldName {
    Stop-ScheduledTask -TaskName 'HDR Auto Switch' -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName 'HDR Auto Switch' -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item (Join-Path ([Environment]::GetFolderPath('Programs')) 'HDR Auto Switch.lnk') -ErrorAction SilentlyContinue
    Remove-Item 'HKCU:\Software\Classes\AppUserModelId\HDRAutoSwitch' -Recurse -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $PSScriptRoot 'HDRAutoSwitch.exe') -ErrorAction SilentlyContinue
}

function Stop-Watcher {
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Get-Process HDRValet, HDRAutoSwitch -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" |
        Where-Object { $_.CommandLine -like '*Watch-Hdr.ps1*' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue; Wait-Process -Id $_.ProcessId -Timeout 5 -ErrorAction SilentlyContinue }
}

if ($Uninstall) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Stop-Watcher
    Remove-OldName
    Remove-Item (Join-Path ([Environment]::GetFolderPath('Programs')) 'HDR Valet.lnk') -ErrorAction SilentlyContinue
    Remove-Item 'HKCU:\Software\Classes\AppUserModelId\HDRValet' -Recurse -ErrorAction SilentlyContinue
    Remove-Item 'HKCU:\Software\Classes\hdrvalet' -Recurse -ErrorAction SilentlyContinue   # Update now link
    "Removed '$TaskName', its Start menu entry, and stopped the watcher."
    return
}

# Files from a downloaded zip are marked as coming from the internet; clear that so they run quietly.
Get-ChildItem $PSScriptRoot -File | Unblock-File -ErrorAction SilentlyContinue

Stop-Watcher   # the launcher can't be rebuilt while it's running
Remove-OldName

# Build the windowless launcher (HDRValet.exe, with the HDR app icon). It runs Watch-Hdr.ps1 with
# no window, so there's no empty terminal window that closes the app when you close it.
& "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Build-Launcher.ps1')
if (-not (Test-Path $Launcher)) { throw "Could not build $Launcher" }

$action = New-ScheduledTaskAction -Execute $Launcher -Argument '-Auto' -WorkingDirectory $PSScriptRoot
# Starts at log on, and is checked every 5 minutes: if it isn't running (it stopped or was closed with
# Exit), it starts again. While it's running, the 5-minute check does nothing.
$trigger  = @(
    (New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"),
    (New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(5) -RepetitionInterval (New-TimeSpan -Minutes 5))
)
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal `
    -Description 'Turns Windows HDR on while an HDR game is running and off when it closes.' -Force | Out-Null
Remove-Item (Join-Path $PSScriptRoot 'exited.flag') -ErrorAction SilentlyContinue   # installing means "run it"
Start-ScheduledTask -TaskName $TaskName
"Installed '$TaskName'. It starts when you log in and is running now."
