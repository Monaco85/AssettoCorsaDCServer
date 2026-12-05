# Installiert oder aktualisiert AssettoServer (https://github.com/compujuckel/AssettoServer) im Ordner server\.
# Die eigenen Daten (Presets, Strecken, Autos, admins.txt) liegen in data\ und bleiben bei Updates erhalten.
#
# Aufruf:  PowerShell -ExecutionPolicy Bypass -File .\install.ps1
#          PowerShell -ExecutionPolicy Bypass -File .\install.ps1 -Version v0.0.55-pre49
#          PowerShell -ExecutionPolicy Bypass -File .\install.ps1 -Neueste      (neueste Version, auch Vorabversionen)
param(
    [string]$Version = "v0.0.55-pre49",
    [switch]$Neueste
)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root   = $PSScriptRoot
$server = Join-Path $root "server"
$data   = Join-Path $root "data"

if ($Neueste) {
    # "releases/latest" kennt nur stabile Versionen (v0.0.54 von 2023), deshalb die Liste nehmen.
    $rel = (Invoke-RestMethod "https://api.github.com/repos/compujuckel/AssettoServer/releases?per_page=10") | Select-Object -First 1
} else {
    $rel = Invoke-RestMethod "https://api.github.com/repos/compujuckel/AssettoServer/releases/tags/$Version"
}
$asset = $rel.assets | Where-Object { $_.name -eq "assetto-server-win-x64.zip" } | Select-Object -First 1
if (-not $asset) { throw "Im Release $($rel.tag_name) gibt es kein assetto-server-win-x64.zip." }

$laeuft = Get-Process AssettoServer -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path.StartsWith($server, [StringComparison]::OrdinalIgnoreCase) }
if ($laeuft) { throw "AssettoServer laeuft noch. Erst beenden, dann erneut installieren." }

Write-Host "Lade AssettoServer $($rel.tag_name) ..."
$zip = Join-Path $env:TEMP "assetto-server-win-x64.zip"
Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing

if (Test-Path $server) { Remove-Item $server -Recurse -Force }
Expand-Archive $zip $server -Force
Remove-Item $zip
Set-Content (Join-Path $server "VERSION.txt") $rel.tag_name -Encoding ASCII

# Ordner und Dateien anlegen, die nicht im Repo liegen
foreach ($d in "content\cars", "content\tracks", "system\data") {
    New-Item -ItemType Directory -Force (Join-Path $data $d) | Out-Null
}
# Die Weboberflaeche sucht wwwroot im Arbeitsordner (data\), deshalb dorthin verlinken.
$www = Join-Path $data "wwwroot"
if (-not (Test-Path $www)) { cmd /c mklink /J "$www" "$server\wwwroot" | Out-Null }

$admins = Join-Path $data "admins.txt"
if (-not (Test-Path $admins)) {
    Set-Content $admins "# Steam-IDs (SteamID64, 17 Ziffern) der Admins, eine pro Zeile" -Encoding ASCII
}

Write-Host "Fertig: AssettoServer $($rel.tag_name) in $server"
Write-Host "Naechste Schritte: Strecken und Autos mit sync-content.ps1 kopieren, dann start.bat."
