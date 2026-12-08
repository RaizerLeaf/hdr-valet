# Asks GitHub whether a newer HDR Valet release exists. Downloads nothing.
# Last line of output: "UPDATE: <version>|<release page>", "UP_TO_DATE: <latest version>",
# or "UPDATE_FAILED: <reason>".
param(
    [Parameter(Mandatory = $true)][string]$CurrentVersion,
    [string]$Repo = 'RaizerLeaf/hdr-valet'
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
try {
    $headers = @{ 'User-Agent' = "HDRValet/$CurrentVersion (+https://github.com/$Repo)"; 'Accept' = 'application/vnd.github+json' }
    $r = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers -TimeoutSec 20 -UseBasicParsing
    $latest = ([string]$r.tag_name) -replace '^v', ''
    if ([version]$latest -gt [version]$CurrentVersion) { "UPDATE: $latest|$($r.html_url)" } else { "UP_TO_DATE: $latest" }
} catch {
    "UPDATE_FAILED: $($_.Exception.Message)"
}
