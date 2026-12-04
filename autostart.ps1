# Als Administrator ausfuehren. Legt eine geplante Aufgabe an, die den Server beim Hochfahren
# des PCs startet (ohne Anmeldung, als SYSTEM) und nach einem Absturz neu startet.
#   Einrichten:  PowerShell -ExecutionPolicy Bypass -File .\autostart.ps1
#   Entfernen:   PowerShell -ExecutionPolicy Bypass -File .\autostart.ps1 -Entfernen
# Das Serverlog steht dann nur in data\logs\, es gibt kein Fenster.
#Requires -RunAsAdministrator
param([switch]$Entfernen)
$name = "AssettoCorsaDCServer"

if ($Entfernen) {
    Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "Aufgabe $name entfernt."
    return
}

$start = Join-Path $PSScriptRoot "start.bat"
$aktion   = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"`"$start`" nopause`"" -WorkingDirectory $PSScriptRoot
$ausloeser = New-ScheduledTaskTrigger -AtStartup
$benutzer = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$optionen = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 `
    -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName $name -Action $aktion -Trigger $ausloeser -Principal $benutzer -Settings $optionen -Force | Out-Null
Write-Host "Aufgabe $name angelegt. Startet beim naechsten Hochfahren."
Write-Host "Jetzt starten:  Start-ScheduledTask $name    Beenden:  Stop-ScheduledTask $name"
