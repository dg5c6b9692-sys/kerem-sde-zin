#!/bin/zsh
# ICON-EU 1-hour rain (owner, 2026-12-17: "add the ICON-EU"): DWD ICON-EU, 7 km (0.0625 degree grid), hourly, via Open-Meteo (free, no key).
# Sampled on ICON-EU's own grid points over Israel: 29.5-33.375 N (the model's south edge is 29.5 N), 34.1875-35.9375 E
# = 63 x 29 = 1,827 points, 19 requests of up to 100 points. Open-Meteo counts every point as one call (free limit 10,000 a day),
# so a run is skipped when the previous copy is under 11 hours old (twice a day; the forecast job runs 4 times a day).
# Open-Meteo "precipitation" is the sum of the PRECEDING hour, so each time is the END of its hour (as the IMS 3-hour windows).
# Args: [out.json] [previous forecast.json]. Output {model, made, me (epoch s), lat0, lon0, step, ny, nx, t:[local hours], v:[one string per
# hour: comma-separated tenths of a mm, empty = 0, "" = dry everywhere]}, up to 90 hours from this hour.
DIR=${0:A:h}; ROOT=${DIR:h}; OUT=${1:-$ROOT/data/rainpic/iconeu.json}; PREV=$2; mkdir -p ${OUT:h}
NOW_S=$(date +%s)
if [[ -n $PREV && -s $PREV ]]; then
  me=$(jq -r '.iconeu.me // 0' $PREV 2>/dev/null); me=${me:-0}
  if (( NOW_S - me < 11*3600 )); then jq -c '.iconeu' $PREV > $OUT; echo "iconeu: previous copy is $(( (NOW_S-me)/60 )) min old, kept"; exit 0; fi
fi
T=$(mktemp -d)
LAT0=29.5; LON0=34.1875; STEP=0.0625; NY=63; NX=29; H=90
awk -v a=$LAT0 -v o=$LON0 -v s=$STEP -v ny=$NY -v nx=$NX 'BEGIN{for(j=0;j<ny;j++)for(i=0;i<nx;i++)printf "%.4f %.4f\n",a+j*s,o+i*s}' > $T/grid.txt
split -l 100 $T/grid.txt $T/g_
k=0
for g in $T/g_*; do
  la=$(cut -d' ' -f1 $g | paste -sd, -); lo=$(cut -d' ' -f2 $g | paste -sd, -); ok=0
  for try in 1 2 3; do
    curl -sf -m 120 -o $T/om_$(printf %03d $k).json "https://api.open-meteo.com/v1/forecast?latitude=$la&longitude=$lo&hourly=precipitation&models=icon_eu&forecast_days=5&timezone=Asia%2FJerusalem" && { ok=1; break }
    sleep 65
  done
  (( ok )) || { echo "iconeu: Open-Meteo request $k failed"; rm -rf $T; exit 1 }
  k=$((k+1)); sleep 11
done
NOW=$(date '+%Y-%m-%dT%H:00')
jq -c -s --arg now "$NOW" --arg made "$(date '+%Y-%m-%d %H:%M')" --argjson me $NOW_S --argjson h $H \
  --argjson lat0 $LAT0 --argjson lon0 $LON0 --argjson step $STEP --argjson nx $NX --argjson ny $NY '
add as $p | ($p[0].hourly.time) as $tt | ([$tt | to_entries[] | select(.value >= $now) | .key] | .[0:$h]) as $ix
| {model: "DWD ICON-EU 7 km (Open-Meteo)", made: $made, me: $me, lat0: $lat0, lon0: $lon0, step: $step, ny: $ny, nx: $nx,
   t: [ $ix[] | $tt[.] | sub("T"; " ") + ":00" ],
   v: [ $ix[] as $i | [ $p[] | .hourly.precipitation[$i] | if . == null then "x" elif . <= 0 then "" else (. * 10 | round | tostring) end ]
        | if all(. == "") then "" else join(",") end ] }' $T/om_*.json > $OUT.tmp
rm -rf $T
[[ $(jq '.t|length' $OUT.tmp) -ge 24 ]] || { rm -f $OUT.tmp; echo "iconeu: too few hours"; exit 1 }
mv $OUT.tmp $OUT
echo "iconeu: $(jq '.t|length' $OUT) hours from $(jq -r '.t[0]' $OUT) to $(jq -r '.t[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
