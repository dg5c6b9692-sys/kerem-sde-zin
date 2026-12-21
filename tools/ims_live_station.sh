#!/usr/bin/env bash
# Sde Boker station air temperature from the IMS public page "Real-time and accumulated observations" (owner, 2026-12-20:
# "take the sde boker online data: https://ims.gov.il/he/Realtimeandaccumulatedobservations"). No token: the page itself reads
# https://ims.gov.il/he/hourly_observations_full (all stations, last 24 h of 10-minute values, ~16 MB, ~1.7 MB gzipped).
# Station "47" there is the same station as API station 98 (30.870, 34.795, 475 m; values and times identical, winter time UTC+2).
# Merges the last 24 h into the apps' station file (default web/docs/data/ims98.json, made by ims_station_json.sh): hourly means
# (>= 3 readings) moved to real Israel time (+1 h in summer time, as ims_station_json.sh), replacing the same hours, last 744 kept;
# days recomputed for dates that now have >= 20 hours. So the GitHub job (no IMS token) keeps the blue station line fresh.
# Args: [json] [station id on the page, default 47]. Plain bash + curl + jq, runs on the Mac and on GitHub.
# LIVE MAP (2026-12-20, owner: "add to the app: online temp, online wind"): with LIVE_OUT=path and LIVE_ST=stations file
# (ims_live_stations.json: sid -> [English name, Hebrew name, lat, lon, height]) it also writes the newest value of every
# station from the same download: {t, obs:[{id,n,he,lat,lon, ta °C, tt, rh %, ws km/h, wd deg (from), g gust km/h, lt}]}
# (IMS station time = winter time UTC+2; wind m/s x 3.6), for the weather app's "Online temp" / "Online wind" layers.
set -e
OUT=${1:-web/docs/data/ims98.json}; SID=${2:-47}; JQ=$(command -v jq || echo /usr/bin/jq); T=$(mktemp -d)
curl -sf --compressed -m 120 -A "Mozilla/5.0" -o "$T/all.json" https://ims.gov.il/he/hourly_observations_full || { echo "ims_live: download failed"; rm -rf "$T"; exit 1; }
"$JQ" -c --arg s "$SID" '.data.hourly_observations_charts[$s].parameters.TD.times // {} | to_entries | map(select(.value != null and .value != "") | [.key[0:13], (.value|tonumber)])' "$T/all.json" > "$T/td.json"
n=$("$JQ" length "$T/td.json"); [ "$n" -ge 6 ] || { echo "ims_live: only $n readings for station $SID"; rm -rf "$T"; exit 1; }
[ -s "$OUT" ] || echo '{"station":"IMS 98 Sde Boker, 2 m in a screen","hours":[],"days":[]}' > "$OUT"
"$JQ" -c --slurpfile td "$T/td.json" --arg up "$(TZ=Asia/Jerusalem date +%Y-%m-%dT%H:%M)" '
 def lastsun(y;m): ([y,m,31,0,0,0,0,0]|mktime) as $d | $d - (($d|gmtime|.[6])*86400);
 def shift: (.[0:4]|tonumber) as $y | ((sub(" ";"T")+":00:00Z")|fromdateiso8601) as $e
   | (lastsun($y;2) - 2*86400 + 7200) as $a | (lastsun($y;9) + 3600) as $b
   | (($e + (if $e>=$a and $e<$b then 3600 else 0 end))|strftime("%Y-%m-%dT%H"));
 ($td[0] | group_by(.[0]) | map(select(length>=3) | [(.[0][0]|shift), (((map(.[1])|add/length)*10)|round/10)])) as $new
 | ($new|map({key:.[0], value:.[1]})|from_entries) as $N
 | (((.hours | map(select(.[0] as $k | $N[$k] == null))) + $new) | sort_by(.[0]) | .[-744:]) as $H
 | ($H|group_by(.[0][0:10])|map(select(length>=20))|map([.[0][0][0:10], (((map(.[1])|add/length)*10)|round/10)])) as $D
 | ($D|map({key:.[0], value:.[1]})|from_entries) as $DN
 | .hours = $H | .updated = $up
 | .days = ((.days | map(select(.[0] as $k | $DN[$k] == null))) + $D | sort_by(.[0]))' "$OUT" > "$T/out.json"
mv "$T/out.json" "$OUT"
if [ -n "$LIVE_OUT" ] && [ -s "$LIVE_ST" ]; then
 "$JQ" -c --slurpfile st "$LIVE_ST" '
  def num: if . == null or . == "" then null else (tonumber? // null) end;
  [.data.hourly_observations_map | to_entries | sort_by(.key)[] | .key as $t | .value | to_entries[] | {id:.key, t:$t[0:16], v:.value}] as $R
  # rain (2026-12-21): last 1 h and 24 h totals from the charts, also for rain-only gauges such as Kefar Hasidim (680)
  | (.data.hourly_observations_charts | with_entries(.value = (.value.parameters as $p
      | ($p.R24.times // {} | to_entries | map(select((.value|num) != null)) | last) as $d
      | if $d then {r24:(($d.value|num)*10|round/10), r1:(($p.R01.times // {} | to_entries | map(select((.value|num) != null)) | last | .value // null | num) as $h | if $h == null then null else ($h*10|round/10) end), rt:$d.key[0:16]} else null end))
      | with_entries(select(.value != null))) as $RN
  | ($R + [$RN | keys[] | {id:., t:null, v:{}}])
  | (group_by(.id)|map(
      (map(select((.v.TD|num)!=null))|last) as $a | (map(select((.v.WS|num)!=null))|last) as $w | $st[0][.[0].id] as $m
      | select($m != null and ($a != null or $w != null or $RN[.[0].id] != null))
      | {id:.[0].id, n:$m[0], he:$m[1], lat:$m[2], lon:$m[3]}
        + (if $a then {ta:((($a.v.TD|num)*10|round)/10), tt:$a.t, rh:(($a.v.RH|num)|if .==null then null else round end)} else {} end)
        + (if $w then {ws:((($w.v.WS|num)*3.6)|round), wd:(($w.v.WD|num)|if .==null then null else round end), g:((($w.v.WSmax|num)//($w.v.WS|num))*3.6|round), lt:$w.t} else {} end)
        + ($RN[.[0].id] // {}))) as $O
  | {t:([$O[]|.tt,.lt|select(.!=null)]|max), obs:$O}' "$T/all.json" > "$T/live.json" && mv "$T/live.json" "$LIVE_OUT" \
 && echo "ims_live: $("$JQ" '[.obs[]|select(.ta!=null)]|length' "$LIVE_OUT") stations with temperature, $("$JQ" '[.obs[]|select(.ws!=null)]|length' "$LIVE_OUT") with wind, to $("$JQ" -r .t "$LIVE_OUT") -> $LIVE_OUT"
fi
rm -rf "$T"
echo "ims_live: station $SID, $n readings, $OUT now to $("$JQ" -r '.hours[-1][0]' "$OUT")"
