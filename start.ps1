# Startet AssettoServer. Wird von start.bat aufgerufen.
#
# 1. Kopiert die Presets aus presets\ nach data\presets\ (dort liest sie der Server).
# 2. Passwort: Steht in data\passwort.txt ein Passwort, wird es in JEDES Preset eingesetzt und der
#    Server erscheint in der oeffentlichen Lobby (REGISTER_TO_LOBBY=1). Ohne passwort.txt ist der
#    Server offen und nicht in der Lobby (REGISTER_TO_LOBBY=0).
#    passwort.txt liegt nicht im Repo, das Passwort wird also nie hochgeladen.
# 3. Startet den Server mit dem Preset aus data\preset.txt (Standard: monza-porsche-cup).
param([string]$Preset)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$data = Join-Path $root "data"
$exe  = Join-Path $root "server\AssettoServer.exe"
$utf8 = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path $exe)) { throw "AssettoServer ist nicht installiert. Erst install.ps1 ausfuehren." }

# Passwort lesen
$passwort = ""
$pwDatei = Join-Path $data "passwort.txt"
if (Test-Path $pwDatei) {
    $zeile = Get-Content $pwDatei -Encoding UTF8 | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith("#") } | Select-Object -First 1
    if ($zeile) { $passwort = $zeile.Trim() }
}
if ($passwort -match '[;\r\n]') { throw "Das Passwort in data\passwort.txt darf kein ; enthalten." }
if ($passwort -and $passwort.Length -lt 8) { Write-Warning "Das Passwort ist kuerzer als 8 Zeichen. Bei einem Server in der Lobby lieber ein laengeres nehmen." }
$lobby = if ($passwort) { "1" } else { "0" }

# Presets bereitstellen. /MIR: data\presets ist danach genau wie presets\ (alte Reste werden entfernt).
$ziel = Join-Path $data "presets"
& robocopy (Join-Path $root "presets") $ziel /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Presets konnten nicht nach $ziel kopiert werden (robocopy $LASTEXITCODE)." }

foreach ($cfg in Get-ChildItem $ziel -Filter server_cfg.ini -Recurse) {
    $text = [IO.File]::ReadAllText($cfg.FullName, $utf8)
    foreach ($schluessel in "PASSWORD", "REGISTER_TO_LOBBY") {
        if ($text -notmatch "(?m)^$schluessel=") { throw "In $($cfg.FullName) fehlt die Zeile $schluessel=." }
    }
    $text = [regex]::Replace($text, "(?m)^PASSWORD=.*?(\r?)$", { param($m) "PASSWORD=$passwort$($m.Groups[1].Value)" })
    $text = [regex]::Replace($text, "(?m)^REGISTER_TO_LOBBY=.*?(\r?)$", { param($m) "REGISTER_TO_LOBBY=$lobby$($m.Groups[1].Value)" })
    [IO.File]::WriteAllText($cfg.FullName, $text, $utf8)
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
Write-Host "Starte AssettoServer mit Preset $Preset ..."

Set-Location $data
& $exe --preset $Preset
exit $LASTEXITCODE
