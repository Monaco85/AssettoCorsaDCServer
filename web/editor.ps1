# Preset-Editor im Browser. Start mit web.bat, dann im Heimnetz http://<IP-des-Heimservers>:8090 oeffnen.
#
# - Nur aus dem Heimnetz erreichbar: Anfragen von oeffentlichen IP-Adressen werden abgelehnt,
#   die Firewall-Regel aus firewall.ps1 erlaubt Port 8090 nur aus dem lokalen Subnetz.
# - Liest und schreibt nur presets\ und data\preset.txt. Passwort (data\passwort.txt) und
#   Admins (data\admins.txt) fasst der Editor nicht an und zeigt sie nicht an.
# - Geloeschte Presets landen in presets-geloescht\, nichts wird endgueltig geloescht.
param(
    [int]$Port = 8090,
    [switch]$NurLokal
)
$ErrorActionPreference = "Stop"
$root        = Split-Path $PSScriptRoot -Parent
$presetsDir  = Join-Path $root "presets"
$papierkorb  = Join-Path $root "presets-geloescht"
$dataDir     = Join-Path $root "data"
$contentDir  = Join-Path $dataDir "content"
$presetTxt   = Join-Path $dataDir "preset.txt"
$indexHtml   = Join-Path $PSScriptRoot "index.html"
$utf8        = New-Object System.Text.UTF8Encoding($false)
$standardPreset = "monza-porsche-cup"
$keineLayouts = @("ai", "data", "ui", "skins", "extension", "texture", "textures", "sfx", "cm_cache")

# ---------------------------------------------------------------- Hilfsfunktionen

class EditorFehler : Exception { EditorFehler([string]$m) : base($m) {} }
function Stop-Editor([string]$text) { throw [EditorFehler]::new($text) }

function Read-Lines([string]$pfad) {
    $l = New-Object System.Collections.Generic.List[string]
    if (Test-Path $pfad) { foreach ($z in [IO.File]::ReadAllLines($pfad, $utf8)) { $l.Add($z) } }
    return ,$l
}
function Write-Lines([string]$pfad, $lines) {
    [IO.File]::WriteAllText($pfad, (($lines -join "`r`n") + "`r`n"), $utf8)
}

# INI zeilenweise bearbeiten, damit Kommentare und unbekannte Eintraege erhalten bleiben
function Find-Section($lines, [string]$sec) {
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($t -match '^\[(.+)\]$') {
            if ($start -ge 0) { return @($start, $i) }
            if ($Matches[1] -ieq $sec) { $start = $i }
        }
    }
    if ($start -ge 0) { return @($start, $lines.Count) }
    return $null
}
function Get-IniValue($lines, [string]$sec, [string]$key) {
    $r = Find-Section $lines $sec
    if (-not $r) { return $null }
    for ($i = $r[0] + 1; $i -lt $r[1]; $i++) {
        if ($lines[$i] -match "^\s*$([regex]::Escape($key))\s*=(.*)$") { return $Matches[1].Trim() }
    }
    return $null
}
function Set-IniValue($lines, [string]$sec, [string]$key, $value) {
    $r = Find-Section $lines $sec
    if (-not $r) {
        if ($lines.Count -and $lines[$lines.Count - 1].Trim()) { $lines.Add("") }
        $lines.Add("[$sec]"); $lines.Add("$key=$value"); return
    }
    $letzte = $r[0]
    for ($i = $r[0] + 1; $i -lt $r[1]; $i++) {
        if ($lines[$i] -match "^\s*$([regex]::Escape($key))\s*=") { $lines[$i] = "$key=$value"; return }
        if ($lines[$i].Trim() -and -not $lines[$i].TrimStart().StartsWith(";")) { $letzte = $i }
    }
    $lines.Insert($letzte + 1, "$key=$value")
}
function Remove-IniSection($lines, [string]$sec) {
    $r = Find-Section $lines $sec
    if ($r) { $lines.RemoveRange($r[0], $r[1] - $r[0]) }
}

# Namen aus ui_car.json / ui_track.json (die Dateien sind oft kein sauberes JSON, deshalb per Regex)
function Get-UiInfo([string]$pfad) {
    $info = @{ name = $null; brand = $null; pitboxes = $null }
    if (-not (Test-Path $pfad)) { return $info }
    try { $t = [IO.File]::ReadAllText($pfad) } catch { return $info }
    foreach ($k in "name", "brand") {
        if ($t -match ('"' + $k + '"\s*:\s*"((?:[^"\\]|\\.)*)"')) {
            $info[$k] = ($Matches[1] -replace '\\"', '"' -replace '\\\\', '\').Trim()
        }
    }
    if ($t -match '"pitboxes"\s*:\s*"?(\d+)') { $info.pitboxes = [int]$Matches[1] }
    return $info
}

function Get-Inhalte {
    $tracks = @()
    $trackRoot = Join-Path $contentDir "tracks"
    if (Test-Path $trackRoot) {
        foreach ($d in Get-ChildItem $trackRoot -Directory | Sort-Object Name) {
            $layouts = @()
            foreach ($l in Get-ChildItem $d.FullName -Directory) {
                if ($keineLayouts -contains $l.Name.ToLower()) { continue }
                if (-not (Test-Path (Join-Path $l.FullName "data"))) { continue }
                $ui = Get-UiInfo (Join-Path $d.FullName "ui\$($l.Name)\ui_track.json")
                $layouts += @{ id = $l.Name; name = $(if ($ui.name) { $ui.name } else { $l.Name }); pitboxes = $ui.pitboxes }
            }
            $ui = Get-UiInfo (Join-Path $d.FullName "ui\ui_track.json")
            $name = $ui.name
            if (-not $name -and $layouts.Count -gt 1) {
                # gemeinsamer Anfang der Layout-Namen, z. B. "Brands Hatch GP" + "Brands Hatch Indy" -> "Brands Hatch"
                $woerter = @($layouts[0].name -split '\s+')
                $n = $woerter.Count
                foreach ($l in $layouts) {
                    $w = @($l.name -split '\s+'); $i = 0
                    while ($i -lt $n -and $i -lt $w.Count -and $w[$i] -eq $woerter[$i]) { $i++ }
                    $n = $i
                }
                if ($n -gt 0) { $name = ($woerter[0..($n - 1)] -join ' ').Trim(' ', '-') }
            }
            if (-not $name) { $name = $d.Name }
            $tracks += @{ id = $d.Name; name = $name; pitboxes = $ui.pitboxes; layouts = @($layouts | Sort-Object { $_.name }) }
        }
    }
    $cars = @()
    $carRoot = Join-Path $contentDir "cars"
    if (Test-Path $carRoot) {
        foreach ($d in Get-ChildItem $carRoot -Directory | Sort-Object Name) {
            $ui = Get-UiInfo (Join-Path $d.FullName "ui\ui_car.json")
            $cars += @{ id = $d.Name; name = $(if ($ui.name) { $ui.name } else { $d.Name }); brand = $ui.brand
                        ok = (Test-Path (Join-Path $d.FullName "data.acd")) }
        }
    }
    return @{ tracks = @($tracks); cars = @($cars) }
}

function Get-StartPreset {
    if (Test-Path $presetTxt) {
        $z = Get-Content $presetTxt | Where-Object { $_.Trim() } | Select-Object -First 1
        if ($z) { return $z.Trim() }
    }
    return $standardPreset
}

function Test-PresetId([string]$id) {
    if ($id -notmatch '^[a-z0-9][a-z0-9_-]{1,40}$') {
        Stop-Editor "Preset-Name nur aus Kleinbuchstaben, Ziffern, - und _ (2 bis 41 Zeichen), z. B. spa-gt3."
    }
}

function Get-PluginMeta([string]$dir) {
    $p = Join-Path $dir "plugin_voting_preset_cfg.yml"
    $m = @{ name = $null; adminOnly = $false }
    if (Test-Path $p) {
        $t = [IO.File]::ReadAllText($p, $utf8)
        if ($t -match "(?m)^\s+Name:\s*(.+?)\s*$") { $m.name = $Matches[1].Trim().Trim("'").Replace("''", "'") }
        if ($t -match "(?m)^\s+AdminOnly:\s*(\w+)") { $m.adminOnly = $Matches[1] -eq "true" }
    }
    return $m
}

function Get-Preset([string]$id) {
    $dir = Join-Path $presetsDir $id
    $cfg = Read-Lines (Join-Path $dir "server_cfg.ini")
    $el  = Read-Lines (Join-Path $dir "entry_list.ini")
    $meta = Get-PluginMeta $dir
    $models = @($el | Where-Object { $_ -match '^\s*MODEL\s*=' } | ForEach-Object { ($_ -split '=', 2)[1].Trim() })
    $num = { param($s, $k, $d) $v = Get-IniValue $cfg $s $k; if ($v -match '^-?\d+$') { [int]$v } else { $d } }
    $sun = & $num "SERVER" "SUN_ANGLE" 16
    $raceLaps = & $num "RACE" "LAPS" 5
    $raceTime = & $num "RACE" "TIME" 0
    return @{
        id = $id
        serverName = Get-IniValue $cfg "SERVER" "NAME"
        voteName = $meta.name
        adminOnly = $meta.adminOnly
        track = Get-IniValue $cfg "SERVER" "TRACK"
        layout = Get-IniValue $cfg "SERVER" "CONFIG_TRACK"
        cars = @((Get-IniValue $cfg "SERVER" "CARS") -split ';' | Where-Object { $_ })
        slots = & $num "SERVER" "MAX_CLIENTS" 10
        abs = & $num "SERVER" "ABS_ALLOWED" 1
        tc = & $num "SERVER" "TC_ALLOWED" 1
        stability = & $num "SERVER" "STABILITY_ALLOWED" 0
        autoclutch = & $num "SERVER" "AUTOCLUTCH_ALLOWED" 1
        blankets = & $num "SERVER" "TYRE_BLANKETS_ALLOWED" 0
        damage = & $num "SERVER" "DAMAGE_MULTIPLIER" 100
        fuel = & $num "SERVER" "FUEL_RATE" 100
        tyreWear = & $num "SERVER" "TYRE_WEAR_RATE" 100
        tyresOut = & $num "SERVER" "ALLOWED_TYRES_OUT" 2
        virtualMirror = & $num "SERVER" "FORCE_VIRTUAL_MIRROR" 0
        practice = $(if (Find-Section $cfg "PRACTICE") { & $num "PRACTICE" "TIME" 10 } else { 0 })
        qualify = $(if (Find-Section $cfg "QUALIFY") { & $num "QUALIFY" "TIME" 10 } else { 0 })
        raceMode = $(if ($raceLaps -le 0 -and $raceTime -gt 0) { "time" } else { "laps" })
        raceLaps = $(if ($raceLaps -gt 0) { $raceLaps } else { 5 })
        raceTime = $(if ($raceTime -gt 0) { $raceTime } else { 20 })
        raceWait = & $num "RACE" "WAIT_TIME" 60
        weather = $(if ($w = Get-IniValue $cfg "WEATHER_0" "GRAPHICS") { $w } else { "3_clear" })
        ambient = & $num "WEATHER_0" "BASE_TEMPERATURE_AMBIENT" 22
        road = & $num "WEATHER_0" "BASE_TEMPERATURE_ROAD" 6
        hour = [Math]::Round(13 + $sun / 16.0, 1)
        models = $models
    }
}

function Get-PresetListe {
    $start = Get-StartPreset
    $liste = @()
    if (Test-Path $presetsDir) {
        foreach ($d in Get-ChildItem $presetsDir -Directory | Sort-Object Name) {
            $cfgPfad = Join-Path $d.FullName "server_cfg.ini"
            if (-not (Test-Path $cfgPfad)) { continue }
            $cfg = Read-Lines $cfgPfad
            $meta = Get-PluginMeta $d.FullName
            $liste += @{
                id = $d.Name
                name = $(if ($meta.name) { $meta.name } else { Get-IniValue $cfg "SERVER" "NAME" })
                track = Get-IniValue $cfg "SERVER" "TRACK"
                layout = Get-IniValue $cfg "SERVER" "CONFIG_TRACK"
                cars = Get-IniValue $cfg "SERVER" "CARS"
                start = ($d.Name -eq $start)
                vote = (Test-Path (Join-Path $d.FullName "plugin_voting_preset_cfg.yml"))
            }
        }
    }
    return @{ presets = @($liste); start = $start }
}

function Get-Zahl($wert, [int]$min, [int]$max, [string]$was) {
    $n = 0
    if ($null -eq $wert -or -not [int]::TryParse([string]$wert, [ref]$n)) { Stop-Editor "$was fehlt oder ist keine Zahl." }
    if ($n -lt $min -or $n -gt $max) { Stop-Editor "$was muss zwischen $min und $max liegen." }
    return $n
}

function Save-Preset($p, [bool]$neu) {
    $id = [string]$p.id
    Test-PresetId $id
    $dir = Join-Path $presetsDir $id
    if ($neu -and (Test-Path $dir)) { Stop-Editor "Ein Preset '$id' gibt es schon." }
    if (-not $neu -and -not (Test-Path $dir)) { Stop-Editor "Preset '$id' nicht gefunden." }

    $serverName = ([string]$p.serverName).Trim()
    if (-not $serverName) { Stop-Editor "Servername fehlt." }
    if ($serverName -match '[\r\n;]') { Stop-Editor "Der Servername darf kein ; enthalten." }
    $voteName = ([string]$p.voteName).Trim(); if (-not $voteName) { $voteName = $serverName }

    $content = Get-Inhalte
    $track = $content.tracks | Where-Object { $_.id -eq [string]$p.track } | Select-Object -First 1
    if (-not $track) { Stop-Editor "Strecke '$($p.track)' liegt nicht auf dem Server. Erst sync-content.ps1 ausfuehren." }
    $layout = [string]$p.layout
    $maxPit = $track.pitboxes
    if ($track.layouts.Count) {
        $lay = $track.layouts | Where-Object { $_.id -eq $layout } | Select-Object -First 1
        if (-not $lay) { Stop-Editor "Bitte ein Layout fuer $($track.name) waehlen." }
        $maxPit = $lay.pitboxes
    } else { $layout = "" }

    $cars = @($p.cars | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)
    if (-not $cars.Count) { Stop-Editor "Mindestens ein Auto waehlen." }
    foreach ($c in $cars) {
        $car = $content.cars | Where-Object { $_.id -eq $c } | Select-Object -First 1
        if (-not $car) { Stop-Editor "Auto '$c' liegt nicht auf dem Server." }
        if (-not $car.ok) { Stop-Editor "Zu '$c' fehlt data.acd auf dem Server, der Server wuerde nicht starten." }
    }
    $maxSlots = if ($maxPit) { $maxPit } else { 50 }
    $slots = Get-Zahl $p.slots 1 $maxSlots "Startplaetze (die Strecke hat $maxSlots Boxen)"

    $vorlage = if (-not $neu) { $dir } elseif (Test-Path (Join-Path $presetsDir $standardPreset)) { Join-Path $presetsDir $standardPreset } else {
        $erstes = Get-ChildItem $presetsDir -Directory | Where-Object { Test-Path (Join-Path $_.FullName "server_cfg.ini") } | Select-Object -First 1
        if (-not $erstes) { Stop-Editor "Kein Preset als Vorlage gefunden." }
        $erstes.FullName
    }
    $cfg = Read-Lines (Join-Path $vorlage "server_cfg.ini")

    Set-IniValue $cfg "SERVER" "NAME" $serverName
    Set-IniValue $cfg "SERVER" "PASSWORD" ""          # setzt start.ps1 beim Start aus data\passwort.txt
    Set-IniValue $cfg "SERVER" "ADMIN_PASSWORD" ""    # Admins stehen in data\admins.txt
    Set-IniValue $cfg "SERVER" "REGISTER_TO_LOBBY" "0"
    Set-IniValue $cfg "SERVER" "TRACK" $track.id
    Set-IniValue $cfg "SERVER" "CONFIG_TRACK" $layout
    Set-IniValue $cfg "SERVER" "CARS" ($cars -join ";")
    Set-IniValue $cfg "SERVER" "MAX_CLIENTS" $slots
    Set-IniValue $cfg "SERVER" "ABS_ALLOWED" (Get-Zahl $p.abs 0 2 "ABS")
    Set-IniValue $cfg "SERVER" "TC_ALLOWED" (Get-Zahl $p.tc 0 2 "Traktionskontrolle")
    Set-IniValue $cfg "SERVER" "STABILITY_ALLOWED" (Get-Zahl $p.stability 0 1 "Stabilitaetskontrolle")
    Set-IniValue $cfg "SERVER" "AUTOCLUTCH_ALLOWED" (Get-Zahl $p.autoclutch 0 1 "Auto-Kupplung")
    Set-IniValue $cfg "SERVER" "TYRE_BLANKETS_ALLOWED" (Get-Zahl $p.blankets 0 1 "Reifenwaermer")
    Set-IniValue $cfg "SERVER" "DAMAGE_MULTIPLIER" (Get-Zahl $p.damage 0 100 "Schaden")
    Set-IniValue $cfg "SERVER" "FUEL_RATE" (Get-Zahl $p.fuel 0 500 "Spritverbrauch")
    Set-IniValue $cfg "SERVER" "TYRE_WEAR_RATE" (Get-Zahl $p.tyreWear 0 500 "Reifenverschleiss")
    Set-IniValue $cfg "SERVER" "ALLOWED_TYRES_OUT" (Get-Zahl $p.tyresOut 0 4 "Raeder neben der Strecke")
    Set-IniValue $cfg "SERVER" "FORCE_VIRTUAL_MIRROR" (Get-Zahl $p.virtualMirror 0 1 "Virtueller Spiegel")
    Set-IniValue $cfg "SERVER" "LEGAL_TYRES" ""
    $stunde = [double]::Parse(([string]$p.hour).Replace(',', '.'), [Globalization.CultureInfo]::InvariantCulture)
    if ($stunde -lt 8 -or $stunde -gt 18) { Stop-Editor "Uhrzeit muss zwischen 8 und 18 Uhr liegen." }
    Set-IniValue $cfg "SERVER" "SUN_ANGLE" ([int][Math]::Round(($stunde - 13) * 16))

    $practice = Get-Zahl $p.practice 0 600 "Training (Minuten)"
    if ($practice -gt 0) { Set-IniValue $cfg "PRACTICE" "NAME" "Practice"; Set-IniValue $cfg "PRACTICE" "TIME" $practice; Set-IniValue $cfg "PRACTICE" "IS_OPEN" 1 }
    else { Remove-IniSection $cfg "PRACTICE" }
    $qualify = Get-Zahl $p.qualify 0 600 "Qualifying (Minuten)"
    if ($qualify -gt 0) { Set-IniValue $cfg "QUALIFY" "NAME" "Qualify"; Set-IniValue $cfg "QUALIFY" "TIME" $qualify; Set-IniValue $cfg "QUALIFY" "IS_OPEN" 1 }
    else { Remove-IniSection $cfg "QUALIFY" }
    Set-IniValue $cfg "RACE" "NAME" "Race"
    if ([string]$p.raceMode -eq "time") {
        Set-IniValue $cfg "RACE" "LAPS" 0
        Set-IniValue $cfg "RACE" "TIME" (Get-Zahl $p.raceTime 1 600 "Renndauer (Minuten)")
    } else {
        Set-IniValue $cfg "RACE" "LAPS" (Get-Zahl $p.raceLaps 1 500 "Runden")
        Set-IniValue $cfg "RACE" "TIME" 0
    }
    Set-IniValue $cfg "RACE" "WAIT_TIME" (Get-Zahl $p.raceWait 0 600 "Wartezeit vor dem Start")
    Set-IniValue $cfg "RACE" "IS_OPEN" 1
    if ($practice -eq 0 -and $qualify -eq 0 -and -not (Find-Section $cfg "RACE")) { Stop-Editor "Mindestens eine Session noetig." }

    $wetter = [string]$p.weather
    if ($wetter -notmatch '^[A-Za-z0-9_]+$') { Stop-Editor "Ungueltiges Wetter." }
    Set-IniValue $cfg "WEATHER_0" "GRAPHICS" $wetter
    Set-IniValue $cfg "WEATHER_0" "BASE_TEMPERATURE_AMBIENT" (Get-Zahl $p.ambient -10 45 "Lufttemperatur")
    Set-IniValue $cfg "WEATHER_0" "BASE_TEMPERATURE_ROAD" (Get-Zahl $p.road 0 30 "Asphalt waermer als Luft")

    # Entry list neu: Startplaetze reihum auf die gewaehlten Autos verteilen
    $el = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $slots; $i++) {
        foreach ($z in "[CAR_$i]", "MODEL=$($cars[$i % $cars.Count])", "SKIN=", "SPECTATOR_MODE=0", "DRIVERNAME=", "TEAM=", "GUID=", "BALLAST=0", "RESTRICTOR=0", "") { $el.Add($z) }
    }

    # Plugin-Datei: Name und AdminOnly setzen, Rest aus der Vorlage
    $pluginVorlage = Join-Path $vorlage "plugin_voting_preset_cfg.yml"
    $plugin = if (Test-Path $pluginVorlage) { [IO.File]::ReadAllText($pluginVorlage, $utf8) } else {
        "EnableReconnect: false`r`nSkipEntryListCheck: true`r`nEnableVote: true`r`nIntervalMinutes: 10080`r`nChangePresetWithoutVotes: false`r`nVoteChoices: 2`r`nMeta:`r`n  Name: x`r`n  AdminOnly: false`r`n"
    }
    $yamlName = "'" + $voteName.Replace("'", "''") + "'"
    $plugin = [regex]::Replace($plugin, "(?m)^(\s+Name:).*?(\r?)$", { param($m) "$($m.Groups[1].Value) $yamlName$($m.Groups[2].Value)" })
    $admin = if ($p.adminOnly) { "true" } else { "false" }
    $plugin = [regex]::Replace($plugin, "(?m)^(\s+AdminOnly:).*?(\r?)$", { param($m) "$($m.Groups[1].Value) $admin$($m.Groups[2].Value)" })

    New-Item -ItemType Directory -Force $dir | Out-Null
    $extra = Join-Path $dir "extra_cfg.yml"
    if ($neu -or -not (Test-Path $extra)) {
        $extraVorlage = Join-Path $vorlage "extra_cfg.yml"
        if (Test-Path $extraVorlage) { Copy-Item $extraVorlage $extra -Force }
        else { [IO.File]::WriteAllText($extra, "EnableUPnP: false`r`nEnablePlugins:`r`n- VotingPresetPlugin`r`nIgnoreConfigurationErrors:`r`n  MissingTrackParams: true`r`n", $utf8) }
    }
    Write-Lines (Join-Path $dir "server_cfg.ini") $cfg
    Write-Lines (Join-Path $dir "entry_list.ini") $el
    [IO.File]::WriteAllText((Join-Path $dir "plugin_voting_preset_cfg.yml"), $plugin, $utf8)
    return Get-Preset $id
}

function Remove-Preset([string]$id) {
    Test-PresetId $id
    $dir = Join-Path $presetsDir $id
    if (-not (Test-Path $dir)) { Stop-Editor "Preset '$id' nicht gefunden." }
    if ((Get-StartPreset) -eq $id) { Stop-Editor "'$id' ist das Start-Preset. Erst ein anderes als Start-Preset waehlen." }
    $rest = @(Get-ChildItem $presetsDir -Directory | Where-Object { $_.Name -ne $id -and (Test-Path (Join-Path $_.FullName "plugin_voting_preset_cfg.yml")) })
    if ($rest.Count -lt 2) { Stop-Editor "Es muessen mindestens 2 Presets bleiben, sonst startet der Streckenwechsel nicht." }
    New-Item -ItemType Directory -Force $papierkorb | Out-Null
    Move-Item $dir (Join-Path $papierkorb ("{0}-{1:yyyyMMdd-HHmmss}" -f $id, (Get-Date)))
}

function Set-StartPreset([string]$id) {
    Test-PresetId $id
    if (-not (Test-Path (Join-Path $presetsDir "$id\server_cfg.ini"))) { Stop-Editor "Preset '$id' nicht gefunden." }
    New-Item -ItemType Directory -Force $dataDir | Out-Null
    [IO.File]::WriteAllText($presetTxt, "$id`r`n", $utf8)
}

function Get-ServerStatus {
    $p = Get-Process AssettoServer -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith((Join-Path $root "server"), [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
    $aktiv = $null
    $log = Get-ChildItem (Join-Path $dataDir "logs") -Filter *.txt -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($p -and $log) { $aktiv = ($log.BaseName -replace '-\d{8}$', '') }
    $seit = $null; if ($p) { try { $seit = $p.StartTime.ToString("dd.MM. HH:mm") } catch { } }
    return @{ laeuft = [bool]$p; seit = $seit; preset = $aktiv }
}

# ---------------------------------------------------------------- HTTP

function Test-Heimnetz([Net.IPAddress]$ip) {
    if ($ip.IsIPv4MappedToIPv6) { $ip = $ip.MapToIPv4() }
    if ([Net.IPAddress]::IsLoopback($ip)) { return $true }
    $b = $ip.GetAddressBytes()
    if ($b.Length -eq 4) {
        return ($b[0] -eq 10) -or ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or ($b[0] -eq 169 -and $b[1] -eq 254)
    }
    return $ip.IsIPv6LinkLocal -or (($b[0] -band 0xfe) -eq 0xfc)
}

function Send-Antwort($ctx, [int]$status, [string]$typ, [byte[]]$bytes) {
    $r = $ctx.Response
    $r.StatusCode = $status
    $r.ContentType = $typ
    $r.Headers["Cache-Control"] = "no-store"
    $r.Headers["X-Content-Type-Options"] = "nosniff"
    $r.ContentLength64 = $bytes.Length
    $r.OutputStream.Write($bytes, 0, $bytes.Length)
    $r.OutputStream.Close()
}
function Send-Json($ctx, $obj, [int]$status = 200) {
    Send-Antwort $ctx $status "application/json; charset=utf-8" ($utf8.GetBytes((ConvertTo-Json $obj -Depth 8 -Compress)))
}

$listener = New-Object Net.HttpListener
$host_ = if ($NurLokal) { "localhost" } else { "+" }
$listener.Prefixes.Add("http://${host_}:$Port/")
try { $listener.Start() }
catch {
    if ($NurLokal) { throw }
    Write-Warning "Port $Port ist fuer das Heimnetz noch nicht freigegeben. Einmal firewall.ps1 als Administrator ausfuehren."
    Write-Warning "Bis dahin nur auf diesem PC erreichbar: http://localhost:$Port"
    $listener = New-Object Net.HttpListener
    $listener.Prefixes.Add("http://localhost:$Port/")
    $listener.Start()
}
Write-Host "Preset-Editor laeuft: http://localhost:$Port  (im Heimnetz: http://<IP-dieses-PCs>:$Port)"
Write-Host "Beenden mit Strg+C oder Fenster schliessen."

try {
    while ($listener.IsListening) {
        $task = $listener.GetContextAsync()
        while (-not $task.Wait(500)) { }
        $ctx = $task.Result
        $req = $ctx.Request
        try {
            if (-not (Test-Heimnetz $req.RemoteEndPoint.Address)) { Send-Json $ctx @{ fehler = "Nur aus dem Heimnetz." } 403; continue }
            $pfad = $req.Url.AbsolutePath.TrimEnd('/')
            $methode = $req.HttpMethod
            # Aendernde Anfragen nur von der eigenen Seite (Schutz gegen fremde Webseiten im Browser)
            if ($methode -ne "GET" -and $req.Headers["X-Preset-Editor"] -ne "1") { Send-Json $ctx @{ fehler = "Nicht erlaubt." } 403; continue }
            $body = $null
            if ($req.HasEntityBody) {
                $sr = New-Object IO.StreamReader($req.InputStream, $utf8)
                $text = $sr.ReadToEnd(); $sr.Close()
                if ($text) { $body = ConvertFrom-Json $text }
            }

            if ($methode -eq "GET" -and ($pfad -eq "" -or $pfad -eq "/index.html")) {
                Send-Antwort $ctx 200 "text/html; charset=utf-8" ([IO.File]::ReadAllBytes($indexHtml))
            }
            elseif ($methode -eq "GET" -and $pfad -eq "/api/content") { Send-Json $ctx (Get-Inhalte) }
            elseif ($methode -eq "GET" -and $pfad -eq "/api/presets") { Send-Json $ctx (Get-PresetListe) }
            elseif ($methode -eq "GET" -and $pfad -eq "/api/status") { Send-Json $ctx (Get-ServerStatus) }
            elseif ($pfad -match '^/api/presets/([^/]+)$') {
                $id = [Uri]::UnescapeDataString($Matches[1])
                Test-PresetId $id
                switch ($methode) {
                    "GET" {
                        if (-not (Test-Path (Join-Path $presetsDir "$id\server_cfg.ini"))) { Stop-Editor "Preset '$id' nicht gefunden." }
                        Send-Json $ctx (Get-Preset $id)
                    }
                    "PUT"    { $body | Add-Member -Force -NotePropertyName id -NotePropertyValue $id; Send-Json $ctx (Save-Preset $body $false) }
                    "DELETE" { Remove-Preset $id; Send-Json $ctx @{ ok = $true } }
                    default  { Send-Json $ctx @{ fehler = "Methode nicht erlaubt." } 405 }
                }
            }
            elseif ($methode -eq "POST" -and $pfad -eq "/api/presets") { Send-Json $ctx (Save-Preset $body $true) 201 }
            elseif ($methode -eq "POST" -and $pfad -eq "/api/start") { Set-StartPreset ([string]$body.id); Send-Json $ctx @{ ok = $true } }
            else { Send-Json $ctx @{ fehler = "Nicht gefunden." } 404 }
        }
        catch [EditorFehler] { try { Send-Json $ctx @{ fehler = $_.Exception.Message } 400 } catch { } }
        catch {
            Write-Warning "$($req.HttpMethod) $($req.Url.AbsolutePath): $($_.Exception.Message)"
            try { Send-Json $ctx @{ fehler = "Interner Fehler: $($_.Exception.Message)" } 500 } catch { }
        }
    }
}
finally { $listener.Stop(); $listener.Close() }
