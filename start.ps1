# Startet AssettoServer. Wird von start.bat aufgerufen.
#
# 1. Kopiert die Presets aus presets\ nach data\presets\ (dort liest sie der Server).
# 2. Passwort: Steht in data\passwort.txt ein Passwort, wird es in JEDES Preset eingesetzt und der
#    Server erscheint in der oeffentlichen Lobby (REGISTER_TO_LOBBY=1). Ohne passwort.txt ist der
#    Server offen und nicht in der Lobby (REGISTER_TO_LOBBY=0).
#    passwort.txt liegt nicht im Repo, das Passwort wird also nie hochgeladen.
#    Admin-Passwort: Steht in data\adminpasswort.txt ein Passwort, wird es als ADMIN_PASSWORD in jedes
#    Preset eingesetzt (im Spiel: /admin <passwort>). Ohne Datei bleibt es leer, Admins dann nur ueber
#    die Steam-IDs in data\admins.txt. Auch adminpasswort.txt liegt nicht im Repo.
# 3. Startet den Server mit dem Preset aus data\preset.txt (Standard: monza-porsche-cup).
param([string]$Preset)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$data = Join-Path $root "data"
$exe  = Join-Path $root "server\AssettoServer.exe"
$utf8 = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path $exe)) { throw "AssettoServer ist nicht installiert. Erst install.ps1 ausfuehren." }

# Passwoerter lesen (erste Zeile, die nicht leer ist und nicht mit # beginnt)
function Read-Passwort([string]$datei, [string]$was) {
    $pfad = Join-Path $data $datei
    if (-not (Test-Path $pfad)) { return "" }
    $zeile = Get-Content $pfad -Encoding UTF8 | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith("#") } | Select-Object -First 1
    if (-not $zeile) { return "" }
    $pw = $zeile.Trim()
    if ($pw -match '[;\r\n]') { throw "Das $was in data\$datei darf kein ; enthalten." }
    if ($pw.Length -lt 8) { Write-Warning "Das $was in data\$datei ist kuerzer als 8 Zeichen. Lieber ein laengeres nehmen." }
    return $pw
}
$passwort      = Read-Passwort "passwort.txt" "Passwort"
$adminPasswort = Read-Passwort "adminpasswort.txt" "Admin-Passwort"
if ($adminPasswort -and $adminPasswort -eq $passwort) {
    throw "Admin-Passwort und Passwort zum Beitreten sind gleich. Dann waere jeder Mitspieler Admin. Bitte verschiedene nehmen."
}
$lobby = if ($passwort) { "1" } else { "0" }

# Presets bereitstellen. /MIR: data\presets ist danach genau wie presets\ (alte Reste werden entfernt).
$ziel = Join-Path $data "presets"
& robocopy (Join-Path $root "presets") $ziel /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Presets konnten nicht nach $ziel kopiert werden (robocopy $LASTEXITCODE)." }

foreach ($cfg in Get-ChildItem $ziel -Filter server_cfg.ini -Recurse) {
    $text = [IO.File]::ReadAllText($cfg.FullName, $utf8)
    foreach ($schluessel in "PASSWORD", "ADMIN_PASSWORD", "REGISTER_TO_LOBBY") {
        if ($text -notmatch "(?m)^$schluessel=") { throw "In $($cfg.FullName) fehlt die Zeile $schluessel=." }
    }
    $text = [regex]::Replace($text, "(?m)^PASSWORD=.*?(\r?)$", { param($m) "PASSWORD=$passwort$($m.Groups[1].Value)" })
    $text = [regex]::Replace($text, "(?m)^ADMIN_PASSWORD=.*?(\r?)$", { param($m) "ADMIN_PASSWORD=$adminPasswort$($m.Groups[1].Value)" })
    $text = [regex]::Replace($text, "(?m)^REGISTER_TO_LOBBY=.*?(\r?)$", { param($m) "REGISTER_TO_LOBBY=$lobby$($m.Groups[1].Value)" })
    [IO.File]::WriteAllText($cfg.FullName, $text, $utf8)
}

# Ortsliste der Strecken (Koordinaten, Zeitzone) von CSP: selbst laden und so aufbereiten,
# dass AssettoServer sie lesen kann (er kennt nur ;-Kommentare, die Liste nutzt seit 12/2026 auch #).
# Eigene Eintraege aus track_params.ini (im Repo) werden ergaenzt, wenn sie fehlen.
$tpDatei = Join-Path $data "cfg\data_track_params.ini"
New-Item -ItemType Directory -Force (Split-Path $tpDatei) | Out-Null
if (-not (Test-Path $tpDatei)) {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest "https://raw.githubusercontent.com/ac-custom-shaders-patch/acc-extension-config/master/config/data_track_params.ini" -OutFile $tpDatei -UseBasicParsing -TimeoutSec 15
    } catch { Write-Warning "Ortsliste der Strecken nicht geladen: $($_.Exception.Message)" }
}
function Read-TrackParams([string]$pfad, $ziel) {
    # Liest eine Ortsliste tolerant ein: Kommentare (# oder ;) und kaputte Zeilen fallen weg,
    # doppelte Abschnitte werden zusammengefuehrt, bei doppelten Schluesseln zaehlt der erste.
    $abschnitt = $null
    foreach ($z in [IO.File]::ReadAllLines($pfad, $utf8)) {
        $t = $z.Trim()
        if (-not $t -or $t.StartsWith("#") -or $t.StartsWith(";")) { continue }
        if ($t -match '^\[(.+)\]$') {
            $abschnitt = $Matches[1].Trim()
            if (-not $ziel.Contains($abschnitt)) { $ziel[$abschnitt] = [ordered]@{} }
            continue
        }
        if (-not $abschnitt -or $t -notmatch '^([^=]+?)\s*=\s*(.*)$') { continue }
        $k = $Matches[1].ToUpper()
        if (-not $ziel[$abschnitt].Contains($k)) { $ziel[$abschnitt][$k] = $Matches[2] }
    }
}
if (Test-Path $tpDatei) {
    $liste = [ordered]@{}
    Read-TrackParams $tpDatei $liste
    $eigene = Join-Path $root "track_params.ini"
    if (Test-Path $eigene) {
        $eigeneListe = [ordered]@{}
        Read-TrackParams $eigene $eigeneListe
        foreach ($k in $eigeneListe.Keys) { if (-not $liste.Contains($k)) { $liste[$k] = $eigeneListe[$k] } }
    }
    $sb = New-Object Text.StringBuilder
    [void]$sb.Append("; Aufbereitet von start.ps1 (Quelle: CSP data_track_params.ini und track_params.ini)`r`n")
    foreach ($k in $liste.Keys) {
        [void]$sb.Append("`r`n[$k]`r`n")
        foreach ($e in $liste[$k].GetEnumerator()) { [void]$sb.Append("$($e.Key)=$($e.Value)`r`n") }
    }
    [IO.File]::WriteAllText($tpDatei, $sb.ToString(), $utf8)
}

# Mod-Strecken ohne Eintrag in der Ortsliste von CSP (cfg\data_track_params.ini) sollen trotzdem starten.
# Ohne Eintrag nimmt der Server UTC als Zeitzone, die Uhrzeit aus dem Preset gilt weiter.
foreach ($extra in Get-ChildItem $ziel -Filter extra_cfg.yml -Recurse) {
    $text = [IO.File]::ReadAllText($extra.FullName, $utf8)
    if ($text -match "(?m)^\s+MissingTrackParams:") { continue }
    if ($text -match "(?m)^IgnoreConfigurationErrors:[ \t]*\r?$") {
        $text = [regex]::Replace($text, "(?m)^(IgnoreConfigurationErrors:[ \t]*)(\r?)$", { param($m) "$($m.Groups[1].Value)$($m.Groups[2].Value)`n  MissingTrackParams: true$($m.Groups[2].Value)" }, 1)
    } elseif ($text -notmatch "(?m)^IgnoreConfigurationErrors:") {
        $text = $text.TrimEnd() + "`r`nIgnoreConfigurationErrors:`r`n  MissingTrackParams: true`r`n"
    } else { continue }
    [IO.File]::WriteAllText($extra.FullName, $text, $utf8)
}

# Preset waehlen
if (-not $Preset) {
    $Preset = "monza-porsche-cup"
    $pDatei = Join-Path $data "preset.txt"
    if (Test-Path $pDatei) {
        $zeile = Get-Content $pDatei | Where-Object { $_.Trim() } | Select-Object -First 1
        if ($zeile) { $Preset = $zeile.Trim() }
    }
}
if (-not (Test-Path (Join-Path $ziel "$Preset\server_cfg.ini"))) {
    throw "Preset `"$Preset`" nicht gefunden: presets\$Preset\server_cfg.ini fehlt."
}

if ($passwort) { Write-Host "Passwort gesetzt, Server erscheint in der Lobby." }
else           { Write-Host "Kein Passwort (data\passwort.txt fehlt oder ist leer): Server offen, nicht in der Lobby." }
if ($adminPasswort) { Write-Host "Admin-Passwort gesetzt (/admin im Chat)." }
Write-Host "Starte AssettoServer mit Preset $Preset ..."

Set-Location $data
& $exe --preset $Preset
exit $LASTEXITCODE
