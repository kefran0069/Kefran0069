#!/usr/bin/env bash
# Diagnostic Wi-Fi pour macOS et Linux
# Lancer :  bash wifi-diag.sh
# Ne modifie rien : lecture seule. Le rapport est enregistre dans wifi-rapport.txt

OUT="$(cd "$(dirname "$0")" && pwd)/wifi-rapport.txt"
: > "$OUT"
log() { echo -e "$*" | tee -a "$OUT"; }
PROBLEMES=()
OS="$(uname)"

log "=== DIAGNOSTIC WI-FI - $(date) ==="

# 1. Connexion Wi-Fi actuelle
log "\n--- Connexion Wi-Fi ---"
if [ "$OS" = "Darwin" ]; then
  INFO="$(system_profiler SPAirPortDataType 2>/dev/null | sed -n '/Current Network Information:/,/Other Local Wi-Fi Networks:/p')"
  log "$INFO"
  RSSI="$(echo "$INFO" | awk -F'[: ]+' '/Signal \/ Noise/{print $4; exit}')"
  CANAL="$(echo "$INFO" | awk -F': ' '/Channel:/{print $2; exit}' | awk '{print $1}')"
  BANDE="$(echo "$INFO" | awk -F': ' '/Channel:/{print $2; exit}')"
  RATE="$(echo "$INFO" | awk -F': ' '/Transmit Rate:/{print $2; exit}')"
  GW="$(route -n get default 2>/dev/null | awk '/gateway/{print $2}')"
else
  IFACE="$(iw dev 2>/dev/null | awk '/Interface/{print $2; exit}')"
  INFO="$(iw dev "$IFACE" link 2>/dev/null)"
  log "$INFO"
  RSSI="$(echo "$INFO" | awk '/signal/{print $2}')"
  FREQ="$(echo "$INFO" | awk '/freq/{print $2}')"
  RATE="$(echo "$INFO" | awk '/rx bitrate/{print int($3)}')"
  [ -n "$FREQ" ] && BANDE="$FREQ MHz" && CANAL="$(nmcli -t -f IN-USE,CHAN dev wifi 2>/dev/null | awk -F: '$1=="*"{print $2}')"
  GW="$(ip route | awk '/default/{print $3; exit}')"
fi

if [ -n "$RSSI" ] && [ "${RSSI%.*}" -lt -67 ]; then PROBLEMES+=("Signal faible (${RSSI} dBm). Rapprochez-vous du routeur, ou ajoutez un repeteur / systeme mesh."); fi
if echo "$BANDE" | grep -Eq '2\.4|^24[0-9]{2} MHz|2GHz'; then PROBLEMES+=("Vous etes sur la bande 2,4 GHz (lente, encombree). Connectez-vous au reseau 5 GHz si possible."); fi
if [ -n "$RATE" ] && [ "${RATE%.*}" -lt 100 ] 2>/dev/null; then PROBLEMES+=("Debit de liaison bas (${RATE} Mbit/s) entre l'ordinateur et le routeur."); fi

# 2. Reseaux voisins (encombrement)
log "\n--- Reseaux a proximite ---"
if [ "$OS" = "Darwin" ]; then
  SCAN="$(system_profiler SPAirPortDataType 2>/dev/null | sed -n '/Other Local Wi-Fi Networks:/,$p')"
  log "$SCAN"
  [ -n "$CANAL" ] && N=$(echo "$SCAN" | grep -c "Channel: $CANAL ")
else
  SCAN="$(nmcli -f SSID,CHAN,SIGNAL dev wifi list 2>/dev/null)"
  log "$SCAN"
  [ -n "$CANAL" ] && N=$(( $(echo "$SCAN" | awk -v c="$CANAL" '$(NF-1)==c' | wc -l) - 1 ))
fi
if [ -n "$N" ]; then
  log "Autres points d'acces sur le canal $CANAL : $N"
  [ "$N" -ge 3 ] && PROBLEMES+=("$N autres reseaux sur le canal $CANAL. Changez de canal dans l'interface du routeur.")
fi

# 3. Ping routeur vs Internet
pingstats() { # hote -> "perte moyenne max"
  local r; r="$(ping -c 30 -i 0.2 "$1" 2>/dev/null)"
  local loss avg max
  loss="$(echo "$r" | grep -Eo '[0-9.]+% packet loss' | cut -d% -f1)"
  read -r avg max < <(echo "$r" | awk -F'/' '/min\/avg\/max/{print int($5), int($6)}')
  echo "${loss%.*} ${avg:-0} ${max:-0}"
}
log "\n--- Routeur : $GW ---"
read -r PR AR MR < <(pingstats "$GW")
read -r PN AN MN < <(pingstats 1.1.1.1)
log "Routeur  : perte ${PR}%  moy ${AR} ms  max ${MR} ms"
log "Internet : perte ${PN}%  moy ${AN} ms  max ${MN} ms"
if [ "${PR:-100}" -gt 1 ] || [ "$AR" -gt 10 ] || [ "$MR" -gt 100 ]; then
  PROBLEMES+=("Liaison ordinateur <-> routeur instable (perte ${PR}%, moy ${AR} ms, max ${MR} ms) : le probleme est le Wi-Fi lui-meme.")
elif [ "${PN:-100}" -gt 1 ] || [ "$AN" -gt 60 ]; then
  PROBLEMES+=("Le Wi-Fi est correct mais Internet est lent (moy ${AN} ms, perte ${PN}%) : probleme cote box/fournisseur d'acces.")
fi

# 4. DNS
T0=$(date +%s%N 2>/dev/null || python3 -c 'import time;print(int(time.time()*1e9))')
nslookup example.com >/dev/null 2>&1 || host example.com >/dev/null 2>&1
T1=$(date +%s%N 2>/dev/null || python3 -c 'import time;print(int(time.time()*1e9))')
DNS=$(( (T1 - T0) / 1000000 ))
log "\nResolution DNS : ${DNS} ms"
[ "$DNS" -gt 150 ] && PROBLEMES+=("DNS lent (${DNS} ms). Essayez 1.1.1.1 ou 8.8.8.8 comme DNS.")

# 5. Appareils connectes
log "\n--- Appareils vus sur le reseau ---"
ARP="$(arp -an 2>/dev/null | grep -v incomplete)"
log "$ARP"
NB=$(echo "$ARP" | grep -c .)
log "Total : $NB"
[ "$NB" -gt 25 ] && PROBLEMES+=("$NB appareils detectes. Verifiez dans le routeur qui consomme la bande passante.")

# 6. Programmes qui utilisent le reseau
log "\n--- Programmes avec le plus de connexions ---"
if command -v lsof >/dev/null; then
  log "$(lsof -nP -iTCP -sTCP:ESTABLISHED 2>/dev/null | awk 'NR>1{print $1}' | sort | uniq -c | sort -rn | head -8)"
fi

# Synthese
log "\n================ SYNTHESE ================"
if [ ${#PROBLEMES[@]} -eq 0 ]; then log "Aucun probleme evident detecte depuis cet ordinateur."
else i=1; for p in "${PROBLEMES[@]}"; do log "$i. $p"; i=$((i+1)); done; fi
log "\nRapport enregistre : $OUT"
