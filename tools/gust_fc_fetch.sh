#!/bin/zsh
# Wind gust forecast (owner, 2026-12-16, "both": IMS has no gust forecast, so the forecast comes from ECMWF IFS 9 km, hourly,
# via Open-Meteo, free, no key): wind_gusts_10m in km/h on a 0.15 degree grid over the IMS COSMO area (29.0-34.5 N, 33.0-36.0 E,
# 38 x 21 = 798 points, 8 requests), every hour from this hour for 90 hours (ECMWF writes hourly to +90 h).
# Since 2026-12-17 (owner: "yes" to an hourly wind like Windy shows) the same requests also bring ECMWF 10 m wind speed (ws, km/h)
# and direction (wd, degrees the wind blows FROM), for the "Wind hourly" button with arrows.
# Args: [out.json] (default data/rainpic/gust.json). Output {model, made, lat0, lon0, step, ny, nx, t:[local hours], v:[one array per hour, km/h]}
DIR=${0:A:h}; ROOT=${DIR:h}; OUT=${1:-$ROOT/data/rainpic/gust.json}; T=$(mktemp -d); mkdir -p ${OUT:h}
LAT0=29.0; LON0=33.0; STEP=0.15; NY=38; NX=21; H=90
awk -v a=$LAT0 -v o=$LON0 -v s=$STEP -v ny=$NY -v nx=$NX 'BEGIN{for(j=0;j<ny;j++)for(i=0;i<nx;i++)printf "%.2f %.2f\n",a+j*s,o+i*s}' > $T/grid.txt
split -l 100 $T/grid.txt $T/g_
k=0
for g in $T/g_*; do
  la=$(cut -d' ' -f1 $g | paste -sd, -); lo=$(cut -d' ' -f2 $g | paste -sd, -); ok=0
  for try in 1 2 3; do
    curl -sf -m 120 -o $T/om_$(printf %03d $k).json "https://api.open-meteo.com/v1/forecast?latitude=$la&longitude=$lo&hourly=wind_gusts_10m,wind_speed_10m,wind_direction_10m&models=ecmwf_ifs&forecast_days=6&timezone=Asia%2FJerusalem&wind_speed_unit=kmh" && { ok=1; break }
    sleep 65
  done
  (( ok )) || { echo "gust: Open-Meteo request $k failed"; rm -rf $T; exit 1 }
  k=$((k+1)); sleep 11
done
NOW=$(date '+%Y-%m-%dT%H:00')
jq -c -s --arg now "$NOW" --arg made "$(date '+%Y-%m-%d %H:%M')" --argjson h $H \
  --argjson lat0 $LAT0 --argjson lon0 $LON0 --argjson step $STEP --argjson nx $NX --argjson ny $NY '
add as $p | ($p[0].hourly.time) as $tt | ([$tt | to_entries[] | select(.value >= $now) | .key] | .[0:$h]) as $ix
| {model: "ECMWF IFS 9 km (Open-Meteo)", made: $made, lat0: $lat0, lon0: $lon0, step: $step, ny: $ny, nx: $nx,
   t: [ $ix[] | $tt[.] | sub("T"; " ") + ":00" ],
   v: [ $ix[] as $i | [ $p[] | .hourly.wind_gusts_10m[$i] | if . == null then null else round end ] ],
   ws: [ $ix[] as $i | [ $p[] | .hourly.wind_speed_10m[$i] | if . == null then null else round end ] ],
   wd: [ $ix[] as $i | [ $p[] | .hourly.wind_direction_10m[$i] | if . == null then null else round end ] ] }' $T/om_*.json > $OUT.tmp
rm -rf $T
[[ $(jq '.t|length' $OUT.tmp) -ge 24 ]] || { rm -f $OUT.tmp; echo "gust: too few hours"; exit 1 }
mv $OUT.tmp $OUT
echo "gust: $(jq '.t|length' $OUT) hours from $(jq -r '.t[0]' $OUT) to $(jq -r '.t[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
