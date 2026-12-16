#!/usr/bin/env bash
# IMS measured wind gusts (owner, 2026-12-16: "add wind gust from IMS to the wind page"): the public IMS last-hour file
# https://ims.gov.il/sites/default/files/ims_data/xml_files/imslasthour.xml (no token; every 10 min, ~80 stations; times in
# Israel winter time; WS / WSmax in m/s, WSmax = strongest gust of each 10 minutes, WDmax its direction).
# Per station: the strongest gust of the last hour, its time and direction, and the latest mean wind; km/h.
# Coordinates from STATIONS (scripts/ims_stations.json = IMS API station list: id, n, lat, lon).
# Args: STATIONS OUT. Portable bash + awk + jq (runs on the Mac and in the GitHub job).
set -e
ST=${1:?stations json}; OUT=${2:?out json}; T=$(mktemp -d)
curl -sfL -m 90 -A "Mozilla/5.0" -o $T/x.xml "https://ims.gov.il/sites/default/files/ims_data/xml_files/imslasthour.xml"
awk 'function v(s){sub(/^[^>]*>/,"",s);sub(/<.*/,"",s);return s}
 /<Observation>/{id="";t="";ws="";g="";gd=""} /<stn_num>/{id=v($0)} /<time_obs>/{t=v($0)} /<WS>/{ws=v($0)} /<WSmax>/{g=v($0)} /<WDmax>/{gd=v($0)}
 /<\/Observation>/{if(g!="")print id"\t"t"\t"ws"\t"g"\t"gd}' $T/x.xml > $T/g.tsv
[ -s $T/g.tsv ] || { echo "gusts: no data"; exit 1; }
jq -c -n --rawfile tsv $T/g.tsv --slurpfile st "$ST" --arg made "$(date '+%Y-%m-%d %H:%M')" '
($st[0] | map({key: (.id|tostring), value: .}) | from_entries) as $S
| ($tsv | split("\n") | map(select(length>0) | split("\t") | {id: .[0], t: .[1], ws: (.[2]|tonumber? // null), g: (.[3]|tonumber), gd: (.[4]|tonumber? // null)})) as $r
| ($r | map(.t) | max) as $last
| { made: $made, t: ($last | sub("T"; " ")),
    obs: [ $r | group_by(.id)[] | select($S[.[0].id]) | (max_by(.g)) as $m | (max_by(.t)) as $l
       | {n: $S[$m.id].n, lat: $S[$m.id].lat, lon: $S[$m.id].lon, g: ($m.g * 3.6 | round), gd: $m.gd, gt: ($m.t[11:16]),
          ws: (if $l.ws == null then null else ($l.ws * 3.6 | round) end), lt: ($l.t[11:16])} ] }' > $OUT
rm -rf $T
echo "gusts: $(jq '.obs|length' $OUT) stations, last $(jq -r .t $OUT), strongest $(jq -r '.obs|max_by(.g)|"\(.g) km/h at \(.n)"' $OUT)"
