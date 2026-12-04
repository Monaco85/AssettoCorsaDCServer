# Als Administrator ausfuehren. Oeffnet die AssettoServer-Ports in der Windows-Firewall.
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
