# AssettoCorsaDCServer

Assetto-Corsa-Server für einen **Windows-Heimserver**, mit [AssettoServer](https://assettoserver.org) statt des Kunos-Servers.

- **Alle Strecken und Autos liegen dauerhaft auf dem Server.** Kopiert werden nur die paar Dateien, die der Server braucht, nicht die Grafik. Neu packen in Content Manager ist nicht nötig.
- **Strecke wechseln im Spiel:** Ein Admin tippt `/presetset monza-porsche-cup` in den Chat, der Server startet mit der neuen Strecke neu.
- **Passwort an einer Stelle:** `data\passwort.txt` gilt für alle Presets und kommt nie ins Repo. Mit Passwort steht der Server in der öffentlichen Lobby.
- Läuft auf Wunsch ab dem Hochfahren, ohne Anmeldung, und startet nach einem Absturz neu.

## Inhalt

| Datei / Ordner | Zweck |
|---|---|
| `install.ps1` | Lädt AssettoServer nach `server\` (auch für Updates) |
| `sync-content.ps1` | Kopiert alle Strecken und Autos aus der AC-Installation nach `data\content` |
| `start.bat` | Startet den Server (setzt vorher das Passwort in alle Presets, siehe `start.ps1`) |
| `web.bat` | Preset-Editor im Browser (Strecke, Autos, Regeln), siehe unten |
| `firewall.ps1` | Öffnet die Ports in der Windows-Firewall, dazu Port 8090 für den Editor (nur Heimnetz) |
| `autostart.ps1` | Server beim Hochfahren starten (geplante Aufgabe) |
| `presets\<name>\` | Ein Preset = Strecke, Autos, Sessions, Wetter |
| `data\` | Alles Lokale, nicht im Repo: Strecken/Autos, `passwort.txt`, `adminpasswort.txt`, `preset.txt`, `admins.txt`, Logs |

## Einrichten auf dem Heimserver

1. Repo klonen oder als ZIP entpacken, z. B. nach `C:\AssettoCorsaDCServer`.
2. PowerShell im Ordner öffnen:
   ```powershell
   PowerShell -ExecutionPolicy Bypass -File .\install.ps1
   ```
3. Als Administrator (einmalig):
   ```powershell
   PowerShell -ExecutionPolicy Bypass -File .\firewall.ps1
   ```
4. Deine Steam-ID (SteamID64, 17 Ziffern, z. B. über steamid.io) in `data\admins.txt` eintragen. Damit bist du im Spiel automatisch Admin.
5. Passwort festlegen (Abschnitt „Passwort und Lobby“).
6. Strecken und Autos kopieren (nächster Abschnitt).
7. `start.bat` doppelklicken. Im Fenster erscheint das Log, am Ende steht `Server startup completed`.

## Strecken und Autos auf den Server

`sync-content.ps1` kopiert **alle** Strecken und Autos, aber pro Auto nur `data.acd`, `collider.kn5` und `ui_car.json`, pro Strecke nur die `.ini`-Dateien, KI-Linien und `ui_track.json`. Das sind einige hundert MB statt vieler GB. Die `ui_*.json` liefern die Namen für den Preset-Editor.

Der Ordner `data` muss dafür vom Spiele-PC aus erreichbar sein: Auf dem Heimserver `C:\AssettoCorsaDCServer` im Netzwerk freigeben (Rechtsklick > Eigenschaften > Freigabe, mit Schreibrecht). Dann **auf dem Spiele-PC**:

```powershell
PowerShell -ExecutionPolicy Bypass -File \\HEIMSERVER\AssettoCorsaDCServer\sync-content.ps1
```

So läuft das Skript direkt aus der Freigabe und schreibt in deren `data`-Ordner, auf dem Spiele-PC braucht es keinen Klon. Meldet Windows „Zugriff verweigert“, einmal mit einem Benutzer des Heimservers anmelden: `net use \\HEIMSERVER\IPC$ /user:HEIMSERVER\BENUTZERNAME`.

- Die AC-Installation wird über Steam gefunden. Sonst `-AcOrdner "D:\SteamLibrary\steamapps\common\assettocorsa"` angeben.
- `-Probe` zeigt nur an, was kopiert würde.
- Nach neuen Mods oder DLCs einfach erneut ausführen, es kopiert nur Neues und Geändertes. Gelöschtes bleibt auf dem Server liegen und stört nicht.

Die Mitspieler brauchen die Strecke und die Autos natürlich selbst. Mods laden sie in Content Manager nach.

## Presets im Browser bearbeiten

Auf dem Heimserver `web.bat` doppelklicken, dann im Browser öffnen:
- auf dem Heimserver selbst: `http://localhost:8090`
- von einem anderen PC oder Handy im Heimnetz: `http://IP-des-Heimservers:8090`

Dort legst du Presets an, bearbeitest, kopierst oder löschst sie: Strecke und Layout, Autos (mit Suche), Startplätze, Hilfen (ABS, TC, …), Schaden, Sprit, Reifenverschleiß, Sessions, Wetter und Uhrzeit. *Beim Serverstart verwenden* schreibt `data\preset.txt`.

- Neue Presets erkennt der Server nach einem Neustart, danach wechseln mit `/presetset <kurzname>`.
- Gelöschte Presets landen in `presets-geloescht\` und lassen sich von dort zurückkopieren.
- Der Editor zeigt und ändert weder das Passwort noch die Admins.
- Nur aus dem Heimnetz erreichbar: Für Port 8090 gibt es keine Weiterleitung im Router, die Firewall-Regel erlaubt nur das lokale Subnetz, und der Editor lehnt Anfragen von öffentlichen Adressen ab.
- Meldet `web.bat`, Port 8090 sei nicht freigegeben, einmal `firewall.ps1` als Administrator ausführen (auch wenn du es schon einmal gemacht hast, es richtet jetzt zusätzlich den Editor ein).

Die Strecken- und Autonamen kommen aus den `ui_*.json`. Hast du `sync-content.ps1` vor dem Editor ausgeführt, einmal neu ausführen, sonst zeigt der Editor nur die Ordnernamen.

## Presets von Hand: Strecke und Autos festlegen

Jedes Preset ist ein Ordner unter `presets\` mit vier Dateien. Beim Start kopiert `start.bat` sie nach `data\presets\` und setzt dort das Passwort ein. Bearbeite immer die Dateien in `presets\`; Änderungen in `data\presets\` werden beim nächsten Start überschrieben.

| Datei | Inhalt |
|---|---|
| `server_cfg.ini` | Name, Strecke (`TRACK`, `CONFIG_TRACK`), Autos (`CARS`), Sessions, Wetter, Hilfen |
| `entry_list.ini` | Ein Block `[CAR_n]` pro Startplatz, `MODEL` muss in `CARS` stehen |
| `extra_cfg.yml` | AssettoServer-Einstellungen (schaltet den Streckenwechsel ein) |
| `plugin_voting_preset_cfg.yml` | Anzeigename des Presets und Regeln für den Streckenwechsel |

Mitgeliefert sind `monza-porsche-cup` und `magione-abarth`. Monza, Magione und der Abarth 500 gehören zum Grundspiel. Der Porsche 911 GT3 Cup 2017 kommt soweit bekannt aus einem Porsche-DLC: Ohne den DLC das Preset auf ein anderes Auto umstellen.

**Neues Preset:** Einen Preset-Ordner kopieren, umbenennen (ohne Leerzeichen), dann anpassen:
- `TRACK` ist der Ordnername unter `content\tracks`. Hat die Strecke Layouts (Unterordner mit `data\`), steht das Layout in `CONFIG_TRACK`, z. B. `TRACK=ks_brands_hatch`, `CONFIG_TRACK=gp`.
- `CARS` sind Ordnernamen unter `content\cars`, getrennt durch `;`.
- In `entry_list.ini` die `MODEL=`-Zeilen anpassen. Mindestens `MAX_CLIENTS` Blöcke.
- In `plugin_voting_preset_cfg.yml` unter `Meta` den `Name` ändern.

Bequemer geht es mit Content Manager: Unter *Server* ein Preset zusammenklicken und speichern, dann `server_cfg.ini` und `entry_list.ini` aus `assettocorsa\server\presets\SERVER_xx\` in den neuen Preset-Ordner kopieren. Danach `ADMIN_PASSWORD` leeren. `PASSWORD` darf stehen bleiben, es wird beim Start ersetzt.

Neue Presets erkennt der Server erst nach einem Neustart.

## Strecke wechseln

- **Im Spiel (Admin):** `/presetlist` zeigt alle Presets, `/presetset <name>` wechselt. Alle Fahrer werden getrennt und verbinden sich neu.
- **Abstimmung:** `/votetrack` zeigt die Wahl, ein Admin startet sie mit `/presetstartvote`.
- **Beim Start:** Den Preset-Namen in `data\preset.txt` schreiben (eine Zeile). Ohne Datei startet `monza-porsche-cup`.
- Das Passwort gilt nach jedem Wechsel weiter, es steht in allen Presets. Ein Wechsel im Spiel gilt bis zum nächsten Neustart des Servers, danach zählt wieder `preset.txt`.

## Verbinden

- **Im Heimnetz:** Content Manager > *Online* > *LAN*, oder direkt `IP-des-Heimservers:9600`.
- **Über das Internet:** Im Router **UDP 9600**, **TCP 9600** und **TCP 8081** an den Heimserver weiterleiten (dem Heimserver im Router eine feste IP geben). Mit Passwort steht der Server in der Lobby: In Content Manager unter *Online* nach dem Servernamen suchen. Ohne Passwort verbinden die Mitspieler über `öffentliche-IP:9600`. Bei DS-Lite oder CGNAT geht das nicht direkt, dann ein VPN wie Tailscale oder ZeroTier für alle Mitspieler.
- Serverinfo: `http://IP:8081/INFO`.
- Die Mitspieler brauchen [Custom Shaders Patch](https://acstuff.club/patch/) (CSP) in Content Manager. Das stellt AssettoServer standardmäßig so ein (`MinimumCSPVersion` in der `extra_cfg.yml`).

## Passwort und Lobby

Das Passwort steht in **einer** Datei: `data\passwort.txt`. Es zählt die erste Zeile, Zeilen mit `#` werden übersprungen. Die Datei liegt nicht im Repo, das Passwort wird also nie hochgeladen.

| `data\passwort.txt` | Beitreten | Öffentliche Lobby |
|---|---|---|
| vorhanden, mit Passwort | nur mit Passwort | ja (`REGISTER_TO_LOBBY=1`) |
| fehlt oder leer | jeder mit der Adresse | nein (`REGISTER_TO_LOBBY=0`) |

`start.bat` setzt beides bei jedem Start in **alle** Presets ein. So ist kein Preset versehentlich offen, auch nicht nach einem Streckenwechsel im Spiel. Die Vorlagen in `presets\` bleiben ohne Passwort.

- Ein langes Passwort nehmen, mindestens 8 Zeichen, besser mehr. In der Lobby sieht jeder den Server.
- `;` ist im Passwort nicht erlaubt.
- Passwort ändern: Datei ändern, Server neu starten.
- AssettoServer stellt im Router nichts per UPnP ein (`EnableUPnP: false`). Die Ports leitest du selbst weiter.

Am sichersten ist es, den Server nur zu starten, wenn ihr fahrt. Dann `autostart.ps1` nicht einrichten.

## Admins und Admin-Passwort

Zwei Wege, Admin zu werden, beide nicht im Repo:

- **Steam-ID in `data\admins.txt`** (eine pro Zeile): Du bist nach dem Verbinden automatisch Admin, ohne Passwort.
- **Admin-Passwort in `data\adminpasswort.txt`** (erste Zeile, wie bei `passwort.txt`): Wer es kennt, tippt im Chat `/admin <passwort>` und ist Admin. Praktisch für Freunde, ohne ihre Steam-ID einzutragen. `start.bat` setzt es bei jedem Start als `ADMIN_PASSWORD` in alle Presets. Ohne Datei bleibt es leer.

Das Admin-Passwort muss sich vom Passwort zum Beitreten unterscheiden, sonst bricht der Start ab (sonst wäre jeder Mitspieler Admin).

Wichtige Befehle für Admins im Chat:

| Befehl | Wirkung |
|---|---|
| `/next_session` | Nächste Session (Training → Quali → Rennen) |
| `/restart_session` | Aktuelle Session neu starten |
| `/presetlist`, `/presetset <name>` | Presets anzeigen, Strecke wechseln |
| `/kick <name>`, `/ban <name>` | Spieler rauswerfen oder sperren |
| `/pit <name>` | Spieler in die Box setzen |
| `/settime 18:30` | Uhrzeit ändern |
| `/say <text>` | Nachricht an alle |

## Dauerbetrieb

Als Administrator:
```powershell
PowerShell -ExecutionPolicy Bypass -File .\autostart.ps1
```
Das legt die geplante Aufgabe `AssettoCorsaDCServer` an: Start beim Hochfahren als SYSTEM, ohne Fenster, Neustart nach Absturz. Das Log steht dann in `data\logs\`.
- Starten / Beenden: `Start-ScheduledTask AssettoCorsaDCServer` / `Stop-ScheduledTask AssettoCorsaDCServer`
- Entfernen: `.\autostart.ps1 -Entfernen`

## Updates

Server beenden, dann `install.ps1` erneut ausführen. Ersetzt wird nur `server\`, alles in `data\` bleibt. Standard ist die getestete Version `v0.0.55-pre49`. Neueste Version (auch Vorabversionen): `.\install.ps1 -Neueste`.

## Fehlersuche

| Problem | Ursache / Lösung |
|---|---|
| `No data.acd found for <auto>` | Auto fehlt auf dem Server: `sync-content.ps1` ausführen, Ordnername in `CARS` prüfen |
| `Preset "..." nicht gefunden` | Name in `data\preset.txt` stimmt nicht mit einem Ordner in `presets\` überein |
| `No track params found for ...` | Tritt nicht mehr auf: Strecken ohne Eintrag in der Ortsliste starten mit Zeitzone UTC. Für die richtige Zeitzone die Strecke in `track_params.ini` eintragen (Ordnername, Koordinaten, Zeitzone) |
| `Unknown file format` / `Duplicated key` in `data_track_params.ini` | Die Ortsliste von CSP hat Fehler. `start.ps1` bereitet sie bei jedem Start auf, also einfach neu starten |
| Server nicht in der Lobby | `data\passwort.txt` fehlt oder ist leer, oder die Ports sind nicht weitergeleitet |
| `/presetset` fehlt oder Preset nicht in `/presetlist` | Steam-ID nicht in `admins.txt`, oder `plugin_voting_preset_cfg.yml` fehlt im Preset |
| Spieler fliegen mit Checksummenfehler raus | Andere Version von Auto/Strecke als auf dem Server: `sync-content.ps1` vom gleichen Stand aus ausführen |
| Nicht im LAN sichtbar | `firewall.ps1` ausführen, Netzwerkprofil „Privat“ |
| Aus dem Internet nicht erreichbar | Portweiterleitung im Router, bei DS-Lite/CGNAT VPN nötig |
| Skript meldet „Ausführung deaktiviert“ | Mit `-ExecutionPolicy Bypass` starten wie oben |

Doku zu allen Optionen: [assettoserver.org](https://assettoserver.org/docs/). Nach dem ersten Start liegt in `data\cfg\reference\` eine kommentierte Vorlage aller Einstellungen.
