# Downloads the current list of games with native HDR from PCGamingWiki and saves it as hdr-library.csv.
# The old file is kept if the download fails or looks incomplete.
# PCGamingWiki content is CC BY-NC-SA 3.0, so hdr-library.csv is too: see DATA-LICENSE.txt.
# Last line of output: "LIBRARY: <count> games (<added> added)" on success, or "LIBRARY_FAILED: <reason>".
param([string]$LibraryPath = (Join-Path $PSScriptRoot 'hdr-library.csv'))

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$headers = @{ 'User-Agent' = 'HDRValet/1.0 (+https://github.com/RaizerLeaf/hdr-valet)' }
$api = 'https://www.pcgamingwiki.com/w/api.php'

try {
    $rows = New-Object System.Collections.Generic.List[object]
    $offset = 0; $page = 300
    while ($true) {
        $wt = "{{#cargo_query:tables=Game,Video|join on=Game._pageID=Video._pageID|where=Video.HDR='true' OR Video.HDR='always on' OR Video.HDR='limited'|fields=Game._pageName,Game.Steam_AppID,Video.HDR|format=list|delimiter=@@ROW@@|order by=Game._pageName|limit=$page|offset=$offset|default=}}"
        $r = Invoke-RestMethod $api -Method Post -Headers $headers -TimeoutSec 120 -Body @{
            action = 'parse'; format = 'json'; contentmodel = 'wikitext'; prop = 'text'; disablelimitreport = '1'; text = $wt }
        if ($r.error) { throw $r.error.info }
        $html = $r.parse.text.'*'
        $html = [regex]::Replace($html, '<p><a [^>]*Special:CargoQuery.*$', '', 'Singleline')
        $n = 0
        foreach ($it in ($html -split '@@ROW@@')) {
            $m = [regex]::Match($it, '<a [^>]*title="([^"]+)"')
            if (-not $m.Success) { continue }
            $name = [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
            $ids = ''
            $a = [regex]::Match($it, 'Steam AppID:</span>(.*?)(,\s*<span class="cargoFieldName">HDR|\)\s*$)', 'Singleline')
            if ($a.Success) { $ids = (([regex]::Matches(($a.Groups[1].Value -replace '<[^>]+>', ' ' -replace '&#\d+;', ' '), '\d+') | ForEach-Object { $_.Value }) -join ' ') }
            $h = [regex]::Match($it, 'HDR:</span>\s*([^)<]+)').Groups[1].Value.Trim().ToLowerInvariant()
            $support = if ($h -eq 'limited') { 'Limited' } else { 'Yes' }
            $rows.Add([pscustomobject]@{ Name = $name; SteamAppIds = $ids; Support = $support })
            $n++
        }
        if ($n -lt $page) { break }
        $offset += $page
        Start-Sleep -Milliseconds 800
    }

    # Sanity check: never replace a good library with an empty or much smaller one.
    $old = @(); if (Test-Path $LibraryPath) { $old = @(Import-Csv $LibraryPath -Encoding UTF8) }
    if ($rows.Count -lt 100 -or ($old.Count -and $rows.Count -lt [int]($old.Count * 0.8))) {
        throw "only $($rows.Count) games received (had $($old.Count)), keeping the old library"
    }
    $oldNames = @{}; foreach ($o in $old) { $oldNames[$o.Name] = $true }
    $added = @($rows | Where-Object { -not $oldNames.ContainsKey($_.Name) }).Count

    $tmp = "$LibraryPath.new"
    $rows | Sort-Object Name -Unique | Export-Csv $tmp -NoTypeInformation -Encoding UTF8
    Move-Item $tmp $LibraryPath -Force
    "LIBRARY: $($rows.Count) games ($added added)"
} catch {
    "LIBRARY_FAILED: $($_.Exception.Message)"
}
