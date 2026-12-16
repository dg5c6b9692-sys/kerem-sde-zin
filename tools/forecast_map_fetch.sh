#!/bin/zsh
# Forecast map data (owner, 2026-12-14: "build an interpolation of all 3 models on an interactive map", IMS ModelMapPanel).
# IMS publishes its model maps (IFS, ICON-IL, COSMO-IL) only as PNG pictures, so the numbers come from:
#   1. IMS official 6-hour forecast for 175 places (public XML, no token):
#      https://ims.gov.il/sites/default/files/ims_data/xml_files/isr_cities_1week_6hr_forecast.xml
#   2. Open-Meteo (free, no key): ECMWF IFS 0.25, NOAA GFS (seamless) on a 0.15 degree grid over Israel (DWD ICON dropped 2026-12-15).
# Output: forecast/data.json (read by forecast/index.html). Times = the IMS forecast times (02, 08, 14, 20 local) from today.
# Rain: IMS "Rain" per 6 h; models = sum of the 6 hourly values ending at that time.
set -e
cd "${0:A:h}/.."
OUT=${1:-forecast/data.json}
T=$(mktemp -d)
mkdir -p forecast
UA="Mozilla/5.0"

# 1. IMS cities
curl -sfL -m 120 -A "$UA" -o $T/ims.xml "https://ims.gov.il/sites/default/files/ims_data/xml_files/isr_cities_1week_6hr_forecast.xml"
ISSUED=$(grep -m1 -o '<IssueDateTime>[^<]*' $T/ims.xml | sed 's/<IssueDateTime>//')
awk '
function v(s){sub(/^[^>]*>/,"",s);sub(/<.*/,"",s);return s}
/<LocationId>/{id=v($0)} /<LocationNameEng>/{n=v($0);gsub(/\t/," ",n);sub(/ +$/,"",n)} /<DisplayLat>/{la=v($0)} /<DisplayLon>/{lo=v($0)} /<DisplayHeight>/{h=v($0)}
/<ForecastTime>/{t=v($0)} /<Temperature>/{tt=v($0)} /<RelativeHumidity>/{rh=v($0)} /<WindSpeed>/{ws=v($0)} /<WindDirection>/{wd=v($0)} /<Rain>/{r=v($0)}
/<\/Forecast>/{print id"\t"n"\t"la"\t"lo"\t"h"\t"t"\t"tt"\t"rh"\t"ws"\t"wd"\t"r}
' $T/ims.xml > $T/ims.tsv
TODAY=$(date +%Y-%m-%d)
# forecast times from today on, present for the first place
awk -F'\t' -v d="$TODAY" '$1==1 && $6>=d {print $6}' $T/ims.tsv | sort -u > $T/times.txt
echo "IMS: $(cut -f1 $T/ims.tsv | sort -u | wc -l | tr -d ' ') places, $(wc -l < $T/times.txt | tr -d ' ') times, issued $ISSUED"

# 2. Open-Meteo grid
# same area as the IMS COSMO maps (c3RainForecast.png, measured 2026-12-14): 29.0-34.5 N, 33.0-36.0 E, every 0.15 deg (owner: "make the output on the app the same")
LAT0=29.0; LON0=33.0; STEP=0.15; NY=38; NX=21
awk -v a=$LAT0 -v o=$LON0 -v s=$STEP -v ny=$NY -v nx=$NX 'BEGIN{for(j=0;j<ny;j++)for(i=0;i<nx;i++)printf "%.2f %.2f\n",a+j*s,o+i*s}' > $T/grid.txt
# outer grid over the region (owner 2026-12-14: "enlarge the models range to full capacity"): 0.35 deg, 26.5-36.3 N, 29.5-40 E
OLAT0=26.5; OLON0=29.5; OSTEP=0.35; ONY=29; ONX=31
awk -v a=$OLAT0 -v o=$OLON0 -v s=$OSTEP -v ny=$ONY -v nx=$ONX 'BEGIN{for(j=0;j<ny;j++)for(i=0;i<nx;i++)printf "%.2f %.2f\n",a+j*s,o+i*s}' > $T/grid2.txt
omget() { # grid file, name
  split -l 78 $1 $T/$2_g_
  local k=0 g
  for g in $T/$2_g_*; do
    la=$(cut -d' ' -f1 $g | paste -sd, -); lo=$(cut -d' ' -f2 $g | paste -sd, -)
    for try in 1 2 3; do
      if curl -sf -m 120 -o $T/$2_om_$(printf %03d $k).json "https://api.open-meteo.com/v1/forecast?latitude=$la&longitude=$lo&hourly=temperature_2m,precipitation,wind_speed_10m,wind_direction_10m,relative_humidity_2m&models=ecmwf_ifs025,gfs_seamless&timezone=Asia%2FJerusalem&forecast_days=8&cell_selection=nearest"; then break; fi
      sleep 20
    done
    k=$((k+1)); sleep 2
  done
  jq -s 'add' $T/$2_om_*.json > $T/$2.json
  echo "Open-Meteo $2: $(jq length $T/$2.json) grid points"
}
omget $T/grid.txt om
# (the wide outer grid, 26.5-36.3 N x 29.5-40 E, was dropped the same day for the COSMO area)

# 3. Assemble
jq -c -n --rawfile tsv $T/ims.tsv --rawfile tl $T/times.txt --slurpfile om $T/om.json \
  --argjson olat0 $OLAT0 --argjson olon0 $OLON0 --argjson ostep $OSTEP --argjson onx $ONX --argjson ony $ONY \
  --arg issued "$ISSUED" --arg made "$(date '+%Y-%m-%d %H:%M')" \
  --argjson lat0 $LAT0 --argjson lon0 $LON0 --argjson step $STEP --argjson nx $NX --argjson ny $NY '
def r1: if . == null then null else (. * 10 | round) / 10 end;
($tl | split("\n") | map(select(length>0))) as $times
| ($tsv | split("\n") | map(select(length>0) | split("\t"))) as $rows
| ($rows | group_by(.[0]|tonumber)) as $byId
| ($byId | map({n: .[0][1], lat: (.[0][2]|tonumber), lon: (.[0][3]|tonumber), h: (.[0][4]|tonumber),
     f: (map({key: .[5], value: .}) | from_entries)})) as $pl
| def imsv(i): [ $times[] as $t | [ $pl[] | (.f[$t][i] // null) | if . == null or . == "" then null else (tonumber|r1) end ] ];
  ($om[0][0].hourly.time) as $ht
| ($ht | to_entries | map({key: .value, value: .key}) | from_entries) as $hix
| ($times | map(sub(" "; "T") | .[0:16] | $hix[.])) as $ti
| def mv(var; m; $o): [ $ti[] as $i | [ $o[] | .hourly[var + "_" + m] as $a | if $i == null then null else $a[$i] | r1 end ] ];
  def rain(m; $o): [ $ti[] as $i | [ $o[] | .hourly["precipitation_" + m] as $a |
       if $i == null then null else ([range([$i-5,0]|max; $i+1) | $a[.] // 0] | add | r1) end ] ];
  def model(m; $o): {t: mv("temperature_2m"; m; $o), h: mv("relative_humidity_2m"; m; $o), w: mv("wind_speed_10m"; m; $o), d: mv("wind_direction_10m"; m; $o), p: rain(m; $o)};
{ made: $made, issued: $issued, times: $times,
  grid: {lat0: $lat0, lon0: $lon0, step: $step, nx: $nx, ny: $ny, elev: [ $om[0][] | .elevation | round ]},
  ims: {pts: [ $pl[] | {n, lat, lon, h} ], t: imsv(6), h: imsv(7), w: imsv(8), d: imsv(9), p: imsv(10)},
  models: {ifs: model("ecmwf_ifs025"; $om[0]), gfs: model("gfs_seamless"; $om[0])} }' > $OUT
rm -rf $T
# IMS COSMO-IL and ICON-IL (il_rain_fetch.sh, 3-hour maps to 90 h, since 2026-12-15 also for COSMO) and ECMWF-IL (rain_picture_fetch.sh,
# the 6-hour ecRainForecast.png) rain read from IMS pictures,
# added as .cosmo, .imsec, .iconil; the page shows them as sources for rain. DWD ICON from Open-Meteo dropped 2026-12-15 (owner).
for pm in cosmo3:cosmo ec:imsec icon3:iconil; do m=${pm%%:*}; key=${pm#*:}; tmp="${OUT:h}/$m.tmp.json"
  # a failed picture model must not stop the run (set -e): the previous copy is kept by the caller (workflow / refresh_all.sh)
  ok=0; if [[ $m == *3 ]]; then zsh ${0:A:h}/il_rain_fetch.sh ${m%3} "$tmp" >&2 && ok=1; else zsh ${0:A:h}/rain_picture_fetch.sh $m "$tmp" >&2 && ok=1; fi
  if (( ok )); then jq -c --slurpfile c "$tmp" --arg k $key '. + {($k): $c[0]}' $OUT > $OUT.tmp && mv $OUT.tmp $OUT; else echo "$m: failed, previous $key kept" >&2; fi; rm -f "$tmp"; done
echo "wrote $OUT ($(wc -c < $OUT | tr -d ' ') bytes)"
