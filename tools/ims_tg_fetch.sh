#!/usr/bin/env bash
# IMS ground temperature now (owner, 2026-12-21: "get from IMS also the ground temp"; chose a map layer of all stations).
# TG = IMS "ground temperature" (thermometer just above the ground, often called grass temperature), measured at ~34 IMS
# stations; NOT at Sde Boker (98). It is only in the token API (not on the public live page), so this needs IMS_TOKEN:
# from the environment (GitHub secret, if the owner adds one) or from ~/Desktop/Kerem  sde zin/scripts/ims.conf (never printed).
# Lists the active stations with an active TG channel (api.ims.gov.il/v1/envista/stations), then /stations/ID/data/latest for
# each, and writes {t, obs:[{id,n,he,lat,lon,tg,ta,tt}]} (°C; tt = IMS station time, winter time UTC+2). Hebrew names are
# taken from ims_live_stations.json (same folder) when a station there lies within 1.5 km.
# Args: [out] (default ~/Desktop/Weather/forecast/tg.json; refresh_all.sh copies it to web/docs/data/tg.json). Keeps the old file when fewer than 5 stations answer. Takes ~1-2 min.
set -e
HERE=$(cd "$(dirname "$0")" && pwd); KEREM="$HOME/Desktop/Kerem  sde zin"
OUT=${1:-$HOME/Desktop/Weather/forecast/tg.json}; JQ=$(command -v jq || echo /usr/bin/jq)
if [ -z "$IMS_TOKEN" ] && [ -f "$KEREM/scripts/ims.conf" ]; then . "$KEREM/scripts/ims.conf"; fi
[ -n "$IMS_TOKEN" ] || { echo "ims_tg: no IMS token"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
api(){ curl -sf -m 40 -H "Authorization: ApiToken $IMS_TOKEN" "https://api.ims.gov.il/v1/envista/$1"; }
api stations > "$T/st.json" || { echo "ims_tg: station list failed"; exit 1; }
"$JQ" -c '[.[]|select(.active)|select([.monitors[]|select(.active and .name=="TG")]|length>0)|{id:.stationId,n:.name,lat:.location.latitude,lon:.location.longitude}]' "$T/st.json" > "$T/tg_st.json"
: > "$T/rows.jsonl"
# IMS answers a quick run of requests (~10) with an HTML error page (HTTP 200): 1.5 s between stations, and on a
# non-JSON answer wait 20 s and try again (up to 3 times)
for id in $("$JQ" -r '.[].id' "$T/tg_st.json"); do
  for k in 1 2 3; do
    api "stations/$id/data/latest" > "$T/one.json" 2>/dev/null || true
    "$JQ" -e '.data[0].channels' "$T/one.json" >/dev/null 2>&1 && break; sleep 20
  done
  # IMS flags many TG readings valid:false although they look normal: keep any value between -20 and 70 °C, with its flag (q)
  "$JQ" -c --argjson id "$id" '.data[0] | def ch(n): [.channels[]|select(.name==n and .value>-20 and .value<70)][0];
     {id:$id, tt:(.datetime[0:16]|sub("T";" ")), tg:(ch("TG").value), q:(ch("TG").valid), ta:(ch("TD").value)}' "$T/one.json" >> "$T/rows.jsonl" 2>/dev/null || true
  sleep 1.5
done
# Sde Boker itself (owner, 2026-12-21: "Sde Boker weather station measures ground temp"): API station 98 has no TG; the IMS
# public archive (no token) has the automatic station 8206's DAILY minimum "temperature near the ground" (tmp_grass_min) from
# 2016, updated about a month behind. Last year and this year, one request each -> .sb {station, days:[[YYYY-MM-DD, °C]]}.
y=$(date +%Y); for yy in $((y-1)) $y; do
  curl -sL --compressed -m 120 -A "Mozilla/5.0" "https://ims.gov.il/he/archive_data/T-24/8206/tmp_grass_min/${yy}01010000/${yy}12312300/1/W/C/M/W" 2>/dev/null \
   | "$JQ" -c '.data.records[]|select((.tmp_grass_min//"")!="")|[(.date|split("/")|.[2]+"-"+.[1]+"-"+.[0]), (.tmp_grass_min|tonumber)]' >> "$T/sb.jsonl" 2>/dev/null || true
done
"$JQ" -s -c '{station:"IMS 8206 Sde Boker (automatic), daily minimum near the ground", days:(sort_by(.[0])|.[-365:])}' "$T/sb.jsonl" > "$T/sb.json"
if [ "$("$JQ" '.days|length' "$T/sb.json")" -lt 30 ] && [ -s "$OUT" ]; then "$JQ" -c '.sb // {days:[]}' "$OUT" > "$T/sb.json"; fi
LS="$HERE/ims_live_stations.json"; [ -s "$LS" ] || { echo '{}' > "$T/ls.json"; LS="$T/ls.json"; }
"$JQ" -n -c --slurpfile st "$T/tg_st.json" --slurpfile ls "$LS" --slurpfile sb "$T/sb.json" --arg up "$(TZ=Asia/Jerusalem date +%Y-%m-%dT%H:%M)" '
  [inputs] as $R | ($ls[0]|to_entries|map(.value)) as $L
  | {t: ([$R[]|select(.tg!=null)|.tt]|max), made:$up, sb:$sb[0],
     obs: [$st[0][] as $s | ($R[]|select(.id==$s.id and .tg!=null)) as $r
       | ($L|map(select((((.[2]-$s.lat)*111)|fabs)<1.5 and (((.[3]-$s.lon)*96)|fabs)<1.5))|.[0][1]) as $he
       | {id:$s.id, n:($s.n|sub("_[0-9]+$";"")|ascii_downcase|gsub("(?<a>(^|[ -])[a-z])";"\(.a|ascii_upcase)")), he:$he,
          lat:$s.lat, lon:$s.lon, tg:$r.tg, q:$r.q, ta:$r.ta, tt:$r.tt}]}' "$T/rows.jsonl" > "$T/out.json"
n=$("$JQ" '.obs|length' "$T/out.json"); [ "$n" -ge 5 ] || { echo "ims_tg: only $n stations, old file kept"; exit 1; }
mv "$T/out.json" "$OUT"; echo "ims_tg: $n stations, newest $("$JQ" -r .t "$OUT")"
