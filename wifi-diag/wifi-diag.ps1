# Diagnostic Wi-Fi pour Windows
# Lancer dans PowerShell :  powershell -ExecutionPolicy Bypass -File .\wifi-diag.ps1
# Ne modifie rien : lecture seule. Le rapport est enregistre dans wifi-rapport.txt

$ErrorActionPreference = "SilentlyContinue"
$out = Join-Path $PSScriptRoot "wifi-rapport.txt"
$problemes = @()
function Log($t) { $t | Tee-Object -FilePath $out -Append }
Remove-Item $out -ErrorAction SilentlyContinue

Log "=== DIAGNOSTIC WI-FI - $(Get-Date) ==="

# 1. Connexion Wi-Fi actuelle
$wlan = netsh wlan show interfaces | Out-String
Log "`n--- Connexion Wi-Fi ---"; Log $wlan
function Field($name) { if ($wlan -match "(?m)^\s*$name\s*:\s*(.+)$") { $Matches[1].Trim() } }
$signal  = (Field "Signal") -replace "%",""
$canal   = Field "Channel|Canal"
$bande   = Field "Band|Bande"
$radio   = Field "Radio type|Type de radio"
$rxRate  = Field "Receive rate \(Mbps\)|R.ception \(Mbits/s\)|Vitesse de r.ception \(Mbits/s\)"
$ssid    = Field "SSID"

if ($signal -and [int]$signal -lt 60) { $problemes += "Signal faible ($signal%). Rapprochez-vous du routeur, ou ajoutez un repeteur / systeme mesh." }
if ($bande -match "2[.,]4") { $problemes += "Vous etes sur la bande 2,4 GHz (lente, encombree). Connectez-vous au reseau 5 GHz si votre routeur en a un." }
if ($radio -match "802\.11[bg]\b|802\.11n") { $problemes += "Norme Wi-Fi ancienne ($radio). La carte Wi-Fi ou le routeur limite le debit." }
if ($rxRate -and [double]$rxRate -lt 100) { $problemes += "Debit de liaison bas ($rxRate Mbit/s) entre le PC et le routeur." }

# 2. Reseaux voisins sur le meme canal (encombrement)
$scan = netsh wlan show networks mode=bssid | Out-String
Log "`n--- Reseaux a proximite ---"; Log $scan
if ($canal) {
  $memeCanal = ([regex]::Matches($scan, "(?m)^\s*(Channel|Canal)\s*:\s*$canal\s*$")).Count - 1
  Log "Autres points d'acces sur le canal $canal : $memeCanal"
  if ($memeCanal -ge 3) { $problemes += "$memeCanal autres reseaux utilisent le canal $canal. Changez de canal dans l'interface du routeur." }
}

# 3. Passerelle (routeur)
$gw = (Get-NetRoute -DestinationPrefix "0.0.0.0/0" | Sort-Object RouteMetric | Select-Object -First 1).NextHop
Log "`n--- Routeur : $gw ---"

function PingStats($h, $n) {
  $r = Test-Connection -ComputerName $h -Count $n -ErrorAction SilentlyContinue
  $ok = @($r).Count
  $lat = if ($ok) { ($r | Measure-Object -Property ResponseTime -Average -Maximum) } else { $null }
  [pscustomobject]@{ Hote=$h; Perte=[math]::Round(100*($n-$ok)/$n); Moy=[math]::Round($lat.Average); Max=$lat.Maximum }
}

$pRouteur = PingStats $gw 30
$pNet     = PingStats "1.1.1.1" 30
Log ($pRouteur | Format-List | Out-String); Log ($pNet | Format-List | Out-String)

if ($pRouteur.Perte -gt 1 -or $pRouteur.Moy -gt 10 -or $pRouteur.Max -gt 100) {
  $problemes += "Liaison PC <-> routeur instable (perte $($pRouteur.Perte)%, moy $($pRouteur.Moy) ms, max $($pRouteur.Max) ms) : le probleme est le Wi-Fi lui-meme."
} elseif ($pNet.Perte -gt 1 -or $pNet.Moy -gt 60) {
  $problemes += "Le Wi-Fi est correct mais Internet est lent (moy $($pNet.Moy) ms, perte $($pNet.Perte)%) : probleme cote box/fournisseur d'acces."
}

# 4. DNS
$t = Measure-Command { Resolve-DnsName "example.com" -DnsOnly -NoHostsFile | Out-Null }
Log "`nResolution DNS : $([math]::Round($t.TotalMilliseconds)) ms"
if ($t.TotalMilliseconds -gt 150) { $problemes += "DNS lent ($([math]::Round($t.TotalMilliseconds)) ms). Essayez 1.1.1.1 ou 8.8.8.8 comme DNS." }

# 5. Appareils connectes
$voisins = Get-NetNeighbor -AddressFamily IPv4 | Where-Object { $_.State -in "Reachable","Stale","Delay" -and $_.IPAddress -notmatch "^(224|239|255)\." }
Log "`n--- Appareils vus sur le reseau : $(@($voisins).Count) ---"
Log ($voisins | Select-Object IPAddress, LinkLayerAddress, State | Format-Table | Out-String)
if (@($voisins).Count -gt 25) { $problemes += "$(@($voisins).Count) appareils detectes. Verifiez dans le routeur qui consomme de la bande passante (streaming, mises a jour, cameras)." }

# 6. Programmes qui utilisent le reseau sur ce PC
Log "`n--- Programmes avec le plus de connexions ---"
Log (Get-NetTCPConnection -State Established | Group-Object OwningProcess | Sort-Object Count -Descending | Select-Object -First 8 |
  ForEach-Object { "{0,4}  {1}" -f $_.Count, (Get-Process -Id $_.Name).ProcessName } | Out-String)

# Synthese
Log "`n================ SYNTHESE ================"
if ($problemes.Count -eq 0) { Log "Aucun probleme evident detecte depuis ce PC." }
else { $i=1; foreach ($p in $problemes) { Log "$i. $p"; $i++ } }
Log "`nRapport enregistre : $out"
