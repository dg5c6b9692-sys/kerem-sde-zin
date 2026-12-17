#!/usr/bin/env bash
# Archive of IMS MEASURED rain (owner, 2026-12-17: "yes" to storing forecasts and measured rain, to later build our own blend of the models).
# Public IMS last-hour file (no token, ~80 stations, a row every 10 minutes, Israel WINTER time all year, Rain = mm in those 10 minutes).
# Appends every 10-minute time not yet stored to ARCHIVE/YYYY-MM.txt, one line per time: "YYYY-MM-DDTHH:MM id=mm id=mm ..." (stations that reported).
# Run every 30 minutes by the GitHub job "Sensor every 30 min"; the file only ever covers the last hour, so a missed run loses data.
# Args: [ARCHIVE dir] (default archive/obs). Portable bash + awk.
set -e
A=${1:-archive/obs}; T=$(mktemp -d); mkdir -p "$A"
curl -sfL -m 90 -A "Mozilla/5.0" -o $T/x.xml "https://ims.gov.il/sites/default/files/ims_data/xml_files/imslasthour.xml"
awk 'function v(s){sub(/^[^>]*>/,"",s);sub(/<.*/,"",s);return s}
 /<Observation>/{id="";t="";r=""} /<stn_num>/{id=v($0)} /<time_obs>/{t=substr(v($0),1,16)} /<Rain>/{r=v($0)}
 /<\/Observation>/{if(t!=""&&r!=""){L[t]=L[t]" "id"="r}}
 END{for(t in L)print t L[t]}' $T/x.xml | sort > $T/new.txt
[ -s $T/new.txt ] || { echo "rain obs: no data"; rm -rf $T; exit 1; }
n=0
while read -r line; do t=${line%% *}; f="$A/${t:0:7}.txt"
  if ! grep -q "^$t " "$f" 2>/dev/null; then echo "$line" >> "$f"; n=$((n+1)); fi
done < $T/new.txt
rm -rf $T
echo "rain obs: $n new 10-minute times stored in $A"
