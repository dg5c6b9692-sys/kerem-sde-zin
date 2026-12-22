#!/bin/zsh
# Hourly rain from a global/regional model via Open-Meteo (free, no key) on the model's own grid over Israel (owner, 2026-12-20:
# "i need the 1 hour runs", "in better resolution"). Shared by ICON-EU (iconeu), ECMWF IFS 9 km (ecmh) and Météo-France ARPEGE (arpege).
# Usage: hourly_rain_fetch.sh KEY [out.json] [previous forecast.json]
#   KEY      model    grid (lat0, lon0, step, ny x nx)                         points
#   iconeu   icon_eu                    29.5, 34.1875, 0.0625, 63 x 29 (native)      1,827
#   ecmh     ecmwf_ifs                  29.5, 34.2,    0.1,    40 x 18 (~native 9 km)   720
#   arpege   meteofrance_arpege_europe  29.5, 34.2,    0.1,    40 x 18 (native 0.1°)    720
# Open-Meteo counts every point as one call (free limit 10,000 a day), so a run is skipped when the previous copy is under 11 hours old
# (twice a day). "precipitation" is the sum of the PRECEDING hour, so each time is the END of its hour.
# Output {model, made, me (epoch s), lat0, lon0, step, ny, nx, t:[local hours], v:[one string per hour: comma-separated tenths of a mm,
# empty = 0, "x" = no data, "" = dry everywhere]}, tt:[one string per hour: 2 m temperature, a char per point = chr(58 + whole degrees), -10..50, "!" = none; added 2026-12-23]}, up to 90 hours from this hour.
DIR=${0:A:h}; ROOT=${DIR:h}; KEY=$1; OUT=${2:-$ROOT/data/rainpic/$KEY.json}; PREV=$3; mkdir -p ${OUT:h}
case $KEY in
  iconeu) MODEL=icon_eu; LABEL="DWD ICON-EU 7 km (Open-Meteo)"; LAT0=29.5; LON0=34.1875; STEP=0.0625; NY=63; NX=29; DAYS=5;;
  ecmh) MODEL=ecmwf_ifs; LABEL="ECMWF IFS 9 km (Open-Meteo)"; LAT0=29.5; LON0=34.2; STEP=0.1; NY=40; NX=18; DAYS=5;;
  arpege) MODEL=meteofrance_arpege_europe; LABEL="Météo-France ARPEGE 0.1° (Open-Meteo)"; LAT0=29.5; LON0=34.2; STEP=0.1; NY=40; NX=18; DAYS=5;;
  *) echo "hourly_rain_fetch: unknown model $KEY"; exit 2;;
esac
H=90; NOW_S=$(date +%s)
if [[ -n $PREV && -s $PREV ]]; then
  me=$(jq -r --arg k $KEY '.[$k].me // 0' $PREV 2>/dev/null); me=${me:-0}
  if (( NOW_S - me < 11*3600 )); then jq -c --arg k $KEY '.[$k]' $PREV > $OUT; echo "$KEY: previous copy is $(( (NOW_S-me)/60 )) min old, kept"; exit 0; fi
fi
T=$(mktemp -d)
awk -v a=$LAT0 -v o=$LON0 -v s=$STEP -v ny=$NY -v nx=$NX 'BEGIN{for(j=0;j<ny;j++)for(i=0;i<nx;i++)printf "%.4f %.4f\n",a+j*s,o+i*s}' > $T/grid.txt
split -l 100 $T/grid.txt $T/g_
k=0
for g in $T/g_*; do
  la=$(cut -d' ' -f1 $g | paste -sd, -); lo=$(cut -d' ' -f2 $g | paste -sd, -); ok=0
  for try in 1 2 3; do
    curl -sf -m 120 -o $T/om_$(printf %03d $k).json "https://api.open-meteo.com/v1/forecast?latitude=$la&longitude=$lo&hourly=precipitation,temperature_2m&models=$MODEL&forecast_days=$DAYS&timezone=Asia%2FJerusalem&cell_selection=nearest" && { ok=1; break }
    sleep 65
  done
  (( ok )) || { echo "$KEY: Open-Meteo request $k failed"; rm -rf $T; exit 1 }
  k=$((k+1)); sleep 11
done
NOW=$(date '+%Y-%m-%dT%H:00')
jq -c -s --arg now "$NOW" --arg made "$(date '+%Y-%m-%d %H:%M')" --argjson me $NOW_S --argjson h $H --arg label "$LABEL" \
  --argjson lat0 $LAT0 --argjson lon0 $LON0 --argjson step $STEP --argjson nx $NX --argjson ny $NY '
add as $p | ($p[0].hourly.time) as $tt | ([$tt | to_entries[] | select(.value >= $now) | .key] | .[0:$h]) as $ix
| {model: $label, made: $made, me: $me, lat0: $lat0, lon0: $lon0, step: $step, ny: $ny, nx: $nx,
   t: [ $ix[] | $tt[.] | sub("T"; " ") + ":00" ],
   v: [ $ix[] as $i | [ $p[] | .hourly.precipitation[$i] | if . == null then "x" elif . <= 0 then "" else (. * 10 | round | tostring) end ]
        | if all(. == "") then "" elif all(. == "x") then null else join(",") end ],
   tt: [ $ix[] as $i | [ $p[] | .hourly.temperature_2m[$i] | if . == null then "!" else ([([. | round, 50] | min), -10] | max) + 58 | [.] | implode end ] | join("") ] }
| .v as $v | ([$v | to_entries[] | select(.value != null) | .key] | last) as $last
| if $last == null then . else .t = .t[0:$last+1] | .v = $v[0:$last+1] | .tt = .tt[0:$last+1] end' $T/om_*.json > $OUT.tmp
rm -rf $T
[[ $(jq '.t|length' $OUT.tmp) -ge 24 ]] || { rm -f $OUT.tmp; echo "$KEY: too few hours"; exit 1 }
mv $OUT.tmp $OUT
echo "$KEY: $(jq '.t|length' $OUT) hours from $(jq -r '.t[0]' $OUT) to $(jq -r '.t[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
