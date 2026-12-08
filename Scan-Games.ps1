# Finds installed games (Steam, GOG, Epic, Heroic, Xbox app, EA, Ubisoft, Battle.net, Riot, Rockstar, Amazon,
# itch.io) and keeps hdr-games.csv up to date:
#   - New games get HDR=Yes when they are in hdr-library.csv (games with native HDR), otherwise HDR=No.
#   - AutoHDR records what the automatic check decided. If you change HDR yourself, your choice is kept.
#   - Rows whose folder is gone are removed, except rows with Launcher=Manual.
# The last line of output is "HDR_ADDED: name|name" listing games that were just switched to HDR=Yes.
param(
    [string]$ListPath = (Join-Path $PSScriptRoot 'hdr-games.csv'),
    [string]$LibraryPath = (Join-Path $PSScriptRoot 'hdr-library.csv')
)

$ErrorActionPreference = 'SilentlyContinue'
$found = New-Object System.Collections.Generic.List[object]

function Add-Game([string]$name, [string]$path, [string]$launcher, [string]$appId = '') {
    if (-not $name -or -not $path) { return }
    $path = ($path -replace '/', '\').TrimEnd('\')
    if (-not (Test-Path -LiteralPath $path)) { return }
    $name = ($name -replace '[\u2122\u00AE\u00A9]', '').Trim()
    $found.Add([pscustomobject]@{ Name = $name; Launcher = $launcher; InstallPath = $path; AppId = $appId })
}

function Read-Json([string]$path) { if (Test-Path -LiteralPath $path) { Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json } }

$NotGames = 'Steamworks|Redistributable|Proton|Steam Linux Runtime|SteamVR|Dedicated Server|\bSDK\b|Soundtrack|Launcher|Battle\.net|^EA app$|GOG GALAXY|Ubisoft Connect|Riot Client|Vanguard|Unreal Engine|^Origin$|Social Club|Amazon Games$'

# ---- Steam ----
$steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam').SteamPath
if ($steam) {
    $libs = @($steam -replace '/', '\')
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) { $libs += [regex]::Matches((Get-Content $vdf -Raw -Encoding UTF8), '"path"\s+"([^"]+)"') | ForEach-Object { $_.Groups[1].Value -replace '\\\\', '\' } }
    foreach ($lib in ($libs | Sort-Object -Unique)) {
        Get-ChildItem (Join-Path $lib 'steamapps') -Filter 'appmanifest_*.acf' | ForEach-Object {
            $t = Get-Content $_.FullName -Raw -Encoding UTF8
            $id = [regex]::Match($t, '"appid"\s+"(\d+)"').Groups[1].Value
            $name = [regex]::Match($t, '"name"\s+"([^"]+)"').Groups[1].Value
            $dir = [regex]::Match($t, '"installdir"\s+"([^"]+)"').Groups[1].Value
            if ($name -notmatch $NotGames) { Add-Game $name (Join-Path $lib "steamapps\common\$dir") 'Steam' $id }
        }
    }
}

# ---- GOG Galaxy (DLC entries share the base game's folder; the shortest name wins) ----
Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games' | ForEach-Object { Get-ItemProperty $_.PSPath } |
    Group-Object { ($_.path -replace '/', '\').TrimEnd('\').ToLowerInvariant() } |
    ForEach-Object { $g = $_.Group | Sort-Object { $_.gameName.Length } | Select-Object -First 1; Add-Game $g.gameName $g.path 'GOG' }

# ---- Heroic (Epic, GOG, Amazon) and standalone Legendary ----
$heroic = Join-Path $env:APPDATA 'heroic'
$leg = Read-Json (Join-Path $heroic 'legendaryConfig\legendary\installed.json')
if ($leg) { $leg.PSObject.Properties.Value | ForEach-Object { Add-Game $_.title $_.install_path 'Epic (Heroic)' } }
$leg2 = Read-Json (Join-Path $env:USERPROFILE '.config\legendary\installed.json')
if ($leg2) { $leg2.PSObject.Properties.Value | ForEach-Object { Add-Game $_.title $_.install_path 'Epic (Legendary)' } }
$hg = Read-Json (Join-Path $heroic 'gog_store\installed.json')
if ($hg) {
    $titles = @{}
    $lib = Read-Json (Join-Path $heroic 'store_cache\gog_library.json')
    if ($lib) { @($lib.games) | ForEach-Object { if ($_.app_name) { $titles[[string]$_.app_name] = $_.title } } }
    $hg.installed | ForEach-Object {
        $n = $titles[[string]$_.appName]; if (-not $n) { $n = Split-Path $_.install_path -Leaf }
        Add-Game $n $_.install_path 'GOG (Heroic)'
    }
}
$nile = Read-Json (Join-Path $heroic 'nile_config\nile\installed.json')
if ($nile) { @($nile) | ForEach-Object { Add-Game (Split-Path $_.path -Leaf) $_.path 'Amazon (Heroic)' } }

# ---- Epic Games Launcher ----
Get-ChildItem 'C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests' -Filter *.item | ForEach-Object {
    $m = Read-Json $_.FullName; Add-Game $m.DisplayName $m.InstallLocation 'Epic'
}

# ---- Xbox app / Game Pass ----
Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root 'XboxGames' } | Where-Object { Test-Path $_ } | ForEach-Object {
    Get-ChildItem $_ -Directory | ForEach-Object {
        $cfg = Join-Path $_.FullName 'Content\MicrosoftGame.config'
        if (Test-Path $cfg) {
            $n = [regex]::Match((Get-Content $cfg -Raw -Encoding UTF8), 'DefaultDisplayName="([^"]+)"').Groups[1].Value
            if (-not $n -or $n -match '^ms-resource:') { $n = $_.Name }
            Add-Game $n (Join-Path $_.FullName 'Content') 'Xbox'
        }
    }
}

# ---- Ubisoft Connect ----
Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs' | ForEach-Object {
    $d = (Get-ItemProperty $_.PSPath).InstallDir; if ($d) { Add-Game (Split-Path ($d.TrimEnd('/', '\')) -Leaf) $d 'Ubisoft' }
}

# ---- Rockstar Games Launcher ----
Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\Rockstar Games' | ForEach-Object {
    $p = Get-ItemProperty $_.PSPath
    if ($p.InstallFolder -and $_.PSChildName -notmatch $NotGames) { Add-Game $_.PSChildName $p.InstallFolder 'Rockstar' }
}

# ---- EA app (its own registry keys) ----
foreach ($root in 'HKLM:\SOFTWARE\WOW6432Node\EA Games', 'HKLM:\SOFTWARE\WOW6432Node\Electronic Arts') {
    Get-ChildItem $root | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath
        $dir = if ($p.'Install Dir') { $p.'Install Dir' } else { $p.InstallDir }
        if ($dir -and $_.PSChildName -notmatch $NotGames -and $_.PSChildName -notmatch '^EA (Desktop|Core)') { Add-Game $_.PSChildName $dir 'EA' }
    }
}

# ---- itch.io ----
Get-ChildItem (Join-Path $env:APPDATA 'itch\apps') -Directory | ForEach-Object { Add-Game $_.Name $_.FullName 'itch.io' }

# ---- Installed-programs list: EA, Battle.net, Riot, Epic, Activision, Bethesda, Ubisoft, Amazon Games ----
$uninstall = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
             'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
             'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
Get-ItemProperty $uninstall | Where-Object {
    $_.DisplayName -and $_.InstallLocation -and $_.DisplayName -notmatch $NotGames -and
    ($_.Publisher -match 'Electronic Arts|Blizzard|Riot Games|Epic Games|Activision|Bethesda|Ubisoft' -or $_.UninstallString -match 'Amazon Game Remover')
} | ForEach-Object {
    $l = if ($_.UninstallString -match 'Amazon Game Remover') { 'Amazon' } else {
        switch -Regex ($_.Publisher) { 'Electronic Arts' { 'EA' } 'Blizzard' { 'Battle.net' } 'Riot' { 'Riot' } 'Epic' { 'Epic' } default { 'Other' } } }
    Add-Game $_.DisplayName $_.InstallLocation $l
}

# ---- De-duplicate: one row per folder; a folder inside another game's folder is dropped ----
$games = New-Object System.Collections.Generic.List[object]
foreach ($g in ($found | Sort-Object { $_.InstallPath.Length }, { -not $_.AppId })) {
    $p = $g.InstallPath.ToLowerInvariant() + '\'
    if ($games | Where-Object { $p.StartsWith($_.InstallPath.ToLowerInvariant() + '\') }) { continue }
    $games.Add($g)
}

# ---- Native-HDR library ----
function Get-NameKey([string]$s) {
    $s = ($s -replace '[\u2122\u00AE\u00A9]', '').ToLowerInvariant()
    $s = $s -replace '[\u2018\u2019]', "'" -replace '&', ' and '
    $s = $s -replace '\b(ultimate|deluxe|complete|definitive|enhanced|standard|gold|premium|digital deluxe|game of the year|goty|anniversary)\s+edition\b', ''
    $roman = @{ 'ii' = '2'; 'iii' = '3'; 'iv' = '4'; 'v' = '5'; 'vi' = '6'; 'vii' = '7'; 'viii' = '8'; 'ix' = '9'; 'x' = '10' }
    $s = [regex]::Replace($s, '\b(ii|iii|iv|vi|vii|viii|ix)\b', { param($m) $roman[$m.Value] })
    ($s -replace '[^a-z0-9]', '')
}
$byApp = @{}; $byName = @{}
if (Test-Path $LibraryPath) {
    foreach ($e in (Import-Csv $LibraryPath -Encoding UTF8)) {
        foreach ($id in ($e.SteamAppIds -split '\s+')) { if ($id) { $byApp[$id] = $e } }
        $byName[(Get-NameKey $e.Name)] = $e
    }
}
function Find-Native($g) {
    if ($g.AppId -and $byApp.ContainsKey($g.AppId)) { return $byApp[$g.AppId] }
    $k = Get-NameKey $g.Name
    if ($k -and $byName.ContainsKey($k)) { return $byName[$k] }
    return $null
}

# ---- Merge with the existing list ----
$existing = @{}
$listStamp = if (Test-Path $ListPath) { (Get-Item $ListPath).LastWriteTimeUtc } else { $null }
if (Test-Path $ListPath) { Import-Csv $ListPath -Encoding UTF8 | ForEach-Object { $existing[($_.InstallPath -replace '/', '\').TrimEnd('\').ToLowerInvariant()] = $_ } }
$out = New-Object System.Collections.Generic.List[object]
$added = 0; $removed = 0
$hdrAdded = New-Object System.Collections.Generic.List[string]
foreach ($g in $games) {
    $k = $g.InstallPath.ToLowerInvariant()
    $native = Find-Native $g
    $auto = if ($native) { 'Yes' } else { 'No' }
    if ($existing.ContainsKey($k)) {
        $row = $existing[$k]; $existing.Remove($k)
        $prevAuto = if ($row.PSObject.Properties['AutoHDR'] -and $row.AutoHDR) { $row.AutoHDR } else { $row.HDR }
        $hdr = $row.HDR
        if ($hdr -eq $prevAuto -and $auto -ne $prevAuto) { $hdr = $auto; if ($auto -eq 'Yes') { $hdrAdded.Add($row.Name) } }
        $support = if ($native) { $native.Support } elseif ($row.Support) { $row.Support } else { 'Not listed' }
        $out.Add([pscustomobject]@{ HDR = $hdr; Name = $row.Name; Launcher = $row.Launcher; Support = $support; AutoHDR = $auto; InstallPath = $row.InstallPath })
    } else {
        $support = if ($native) { $native.Support } else { 'Not listed' }
        $out.Add([pscustomobject]@{ HDR = $auto; Name = $g.Name; Launcher = $g.Launcher; Support = $support; AutoHDR = $auto; InstallPath = $g.InstallPath })
        $added++
        if ($auto -eq 'Yes') { $hdrAdded.Add($g.Name) }
    }
}
foreach ($row in $existing.Values) {
    if ($row.Launcher -eq 'Manual' -or (Test-Path -LiteralPath $row.InstallPath)) {
        $out.Add([pscustomobject]@{ HDR = $row.HDR; Name = $row.Name; Launcher = $row.Launcher; Support = $row.Support; AutoHDR = $(if ($row.PSObject.Properties['AutoHDR']) { $row.AutoHDR } else { '' }); InstallPath = $row.InstallPath })
    } else { $removed++ }
}

foreach ($o in $out) { if ($o.Support -eq 'Limited') { $o.Support = 'Yes' } }
$new = $out | Sort-Object Name | Select-Object HDR, Name, Launcher, Support, AutoHDR, InstallPath | ConvertTo-Csv -NoTypeInformation
# If the list was edited (e.g. in the game list window) while this scan ran, don't overwrite it:
# say so, and the tray app scans again from the edited list.
$nowStamp = if (Test-Path $ListPath) { (Get-Item $ListPath).LastWriteTimeUtc } else { $null }
if ($nowStamp -ne $listStamp) { 'LIST_CHANGED'; return }
$old = if (Test-Path $ListPath) { Get-Content $ListPath -Encoding UTF8 } else { @() }
if ((@($new) -join "`n") -ne (@($old) -join "`n")) { $new | Set-Content $ListPath -Encoding UTF8 }   # only write when something changed
"{0} games in list ({1} new, {2} removed, {3} with HDR)." -f $out.Count, $added, $removed, @($out | Where-Object HDR -eq 'Yes').Count
"HDR_ADDED: " + ($hdrAdded -join '|')
