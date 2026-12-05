# Als Administrator ausfuehren. Oeffnet die AssettoServer-Ports in der Windows-Firewall
# und den Port 8090 fuer den Preset-Editor (nur aus dem Heimnetz).
# Mehrfaches Ausfuehren schadet nicht: vorhandene Regeln werden ersetzt.
# Andere Ports in server_cfg.ini? Dann hier anpassen.
#Requires -RunAsAdministrator
$regeln = @(
    @{ Name = "AC Server UDP 9600"; Protokoll = "UDP"; Port = 9600 },
    @{ Name = "AC Server TCP 9600"; Protokoll = "TCP"; Port = 9600 },
    @{ Name = "AC Server HTTP 8081"; Protokoll = "TCP"; Port = 8081 }
)
foreach ($r in $regeln) {
    Get-NetFirewallRule -DisplayName $r.Name -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName $r.Name -Direction Inbound -Protocol $r.Protokoll -LocalPort $r.Port -Action Allow | Out-Null
    Write-Host "Regel gesetzt: $($r.Name)"
}
# Preset-Editor: Port 8090 nur aus dem lokalen Subnetz, nicht aus dem Internet
Get-NetFirewallRule -DisplayName "AC Preset-Editor 8090" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName "AC Preset-Editor 8090" -Direction Inbound -Protocol TCP -LocalPort 8090 -RemoteAddress LocalSubnet -Action Allow | Out-Null
Write-Host "Regel gesetzt: AC Preset-Editor 8090 (nur Heimnetz)"
# Damit web.bat den Port ohne Administratorrechte oeffnen darf
netsh http delete urlacl url=http://+:8090/ 2>&1 | Out-Null
netsh http add urlacl url=http://+:8090/ sddl="D:(A;;GX;;;WD)" | Out-Null
Write-Host "Port 8090 fuer den Preset-Editor freigegeben."
