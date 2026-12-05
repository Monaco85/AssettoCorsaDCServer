# Kopiert ALLE Strecken und Autos aus der Assetto-Corsa-Installation in den Server (data\content).
# Kopiert werden nur die Dateien, die der Server braucht (wenige MB pro Auto/Strecke):
#   Autos:    data.acd, collider.kn5, ui_car.json (Name fuer den Web-Editor)
#   Strecken: *.ini (surfaces.ini, models*.ini, drs_zones.ini ...), KI-Linien (*.ai, *.aip), ui_track.json
#   dazu system\data\surfaces.ini
# Danach laesst sich jede Strecke und jedes Auto per Preset nutzen, ohne neu zu packen.
# Nach neuen Mods/DLCs einfach erneut ausfuehren, es kopiert nur Geaendertes.
#
# Auf dem Spiele-PC ausfuehren, Ziel ist der data-Ordner auf dem Heimserver (Netzwerkfreigabe):
#   PowerShell -ExecutionPolicy Bypass -File .\sync-content.ps1 -Ziel \HEIMSERVER\AssettoCorsaDCServer\data
# Oder auf dem Heimserver selbst, wenn dort AC installiert ist:
#   PowerShell -ExecutionPolicy Bypass -File .\sync-content.ps1
# Optionen:
#   -AcOrdner "D:\SteamLibrary\steamapps\common\assettocorsa"   wenn AC nicht automatisch gefunden wird
#   -Probe                                                       nur anzeigen, nichts kopieren
param(
    [string]$Ziel = (Join-Path $PSScriptRoot "data"),
    [string]$AcOrdner,
    [switch]$Probe
)
$ErrorActionPreference = "Stop"

function Find-AcOrdner {
    $steam = $null
    foreach ($k in "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam", "HKCU:\SOFTWARE\Valve\Steam") {
        $p = Get-ItemProperty $k -ErrorAction SilentlyContinue
        if ($p.InstallPath) { $steam = $p.InstallPath; break }
        if ($p.SteamPath)   { $steam = $p.SteamPath -replace "/", "\"; break }
    }
    if (-not $steam) { return $null }
    $bibliotheken = @($steam)
    $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
    if (Test-Path $vdf) {
        foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
            $bibliotheken += $m.Groups[1].Value -replace "\\\\", "\"
        }
    }
    foreach ($b in $bibliotheken | Select-Object -Unique) {
        $ac = Join-Path $b "steamapps\common\assettocorsa"
        if (Test-Path (Join-Path $ac "content")) { return $ac }
    }
    return $null
}

if (-not $AcOrdner) { $AcOrdner = Find-AcOrdner }
if (-not $AcOrdner -or -not (Test-Path (Join-Path $AcOrdner "content\cars"))) {
    throw "Assetto Corsa nicht gefunden. Ordner mit -AcOrdner angeben (der Ordner, in dem content\ liegt)."
}
if (-not (Test-Path $Ziel)) { throw "Ziel $Ziel nicht gefunden. Pfad zum data-Ordner des Servers angeben." }
Write-Host "Quelle: $AcOrdner"
Write-Host "Ziel:   $Ziel"

$gemeinsam = @("/S", "/R:1", "/W:1", "/NP", "/NDL", "/NJH", "/XJ")
if ($Probe) { $gemeinsam += "/L" }

$teile = @(
    @{ Von = "content\cars";   Nach = "content\cars";   Dateien = @("data.acd", "collider.kn5", "ui_car.json") },
    @{ Von = "content\tracks"; Nach = "content\tracks"; Dateien = @("*.ini", "*.ai", "*.aip", "ui_track.json") },
    @{ Von = "system\data";    Nach = "system\data";    Dateien = @("surfaces.ini") }
)
$fehler = $false
foreach ($t in $teile) {
    $von  = Join-Path $AcOrdner $t.Von
    $nach = Join-Path $Ziel $t.Nach
    Write-Host ""
    Write-Host "== $($t.Von)"
    $argumente = @($von, $nach) + $t.Dateien + $gemeinsam
    if ($t.Von -eq "system\data") { $argumente = $argumente | Where-Object { $_ -ne "/S" } }
    & robocopy @argumente | Where-Object { $_ -match "\S" } | Select-Object -Last 12
    # robocopy: 0-7 = ok, ab 8 = Fehler
    if ($LASTEXITCODE -ge 8) { $fehler = $true; Write-Warning "robocopy meldet Fehler ($LASTEXITCODE) bei $($t.Von)" }
}

$autos    = @(Get-ChildItem (Join-Path $Ziel "content\cars")   -Directory -ErrorAction SilentlyContinue).Count
$strecken = @(Get-ChildItem (Join-Path $Ziel "content\tracks") -Directory -ErrorAction SilentlyContinue).Count
Write-Host ""
if ($Probe) { Write-Host "Probelauf, nichts kopiert." } else { Write-Host "Auf dem Server: $autos Autos, $strecken Strecken." }
if ($fehler) { exit 1 }
