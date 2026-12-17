#!/bin/zsh
# Forecast map data (owner, 2026-12-14: "build an interpolation of all 3 models on an interactive map", IMS ModelMapPanel).
# IMS publishes its model maps (IFS, ICON-IL, COSMO-IL) only as PNG pictures, so the numbers come from:
#   1. IMS official 6-hour forecast for 175 places (public XML, no token):
#      https://ims.gov.il/sites/default/files/ims_data/xml_files/isr_cities_1week_6hr_forecast.xml
#   (2. Open-Meteo ECMWF IFS / GFS: dropped 2026-12-16, only 3-hour and daily sources are kept)
# Output: forecast/data.json (read by forecast/index.html). The IMS places give the map labels; the values come from the IMS pictures below.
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

# 2. (Open-Meteo ECMWF IFS / NOAA GFS grid dropped 2026-12-16, owner: "take out the 6 h option including the models that give only 6 h";
#    the IMS places stay for the map labels and place names only)
jq -c -n --rawfile tsv $T/ims.tsv --arg issued "$ISSUED" --arg made "$(date '+%Y-%m-%d %H:%M')" '
($tsv | split("\n") | map(select(length>0) | split("\t")) | group_by(.[0]|tonumber)) as $byId
| { made: $made, issued: $issued, times: [],
    ims: {pts: [ $byId[] | {n: .[0][1], lat: (.[0][2]|tonumber), lon: (.[0][3]|tonumber), h: (.[0][4]|tonumber)} ]},
    imsec: {} }' > $OUT
# imsec {} (the old 6-hour ECMWF-IL picture): an empty object, so the workflow's "keep the previous copy" step does not bring the old one back
rm -rf $T
# IMS rain in 3-hour steps read from the IMS pictures (il_rain_fetch.sh, +3..+90 h): COSMO-IL (.cosmo), ECMWF-IL (.ifsil, IMS IFS
# precip3hr maps, since 2026-12-16) and ICON-IL (.iconil); IMS AI daily max/min temperature and max wind (.ai, ims_ai_fetch.sh, 15 days).
# A failed model must not stop the run (set -e): its copy is taken from the previous forecast.json (site copy) when there is one.
PREV=""; for f in docs/data/forecast.json web/docs/data/forecast.json; do [[ -s $f ]] && { PREV=$f; break }; done
# Wind gusts (2026-12-16): .gust = ECMWF IFS 9 km hourly gust forecast (gust_fc_fetch.sh), .gobs = IMS measured gusts of the last hour (ims_gust_obs.sh; the 30-minute job also writes docs/data/gusts.json).
# ICON-EU 1-hour rain (2026-12-17): .iconeu from iconeu_fetch.sh (Open-Meteo, at most twice a day: it keeps the previous copy when under 11 h old).
for pm in cosmo3:cosmo ifs3:ifsil icon3:iconil iconeu:iconeu ai:ai gust:gust gobs:gobs; do m=${pm%%:*}; key=${pm#*:}; tmp="${OUT:h}/$m.tmp.json"
  ok=0; case $m in
    ai) zsh ${0:A:h}/ims_ai_fetch.sh "$tmp" >&2 && ok=1;;
    gust) zsh ${0:A:h}/gust_fc_fetch.sh "$tmp" >&2 && ok=1;;
    iconeu) zsh ${0:A:h}/iconeu_fetch.sh "$tmp" "$PREV" >&2 && ok=1;;
    gobs) bash ${0:A:h}/ims_gust_obs.sh ${0:A:h}/ims_stations.json "$tmp" >&2 && ok=1;;
    *) zsh ${0:A:h}/il_rain_fetch.sh ${m%3} "$tmp" >&2 && ok=1;;
  esac
  if (( ok )); then jq -c --slurpfile c "$tmp" --arg k $key '. + {($k): $c[0]}' $OUT > $OUT.tmp && mv $OUT.tmp $OUT
  elif [[ -n $PREV ]] && jq -e --arg k $key 'has($k)' $PREV >/dev/null; then jq -c --slurpfile p $PREV --arg k $key '. + {($k): $p[0][$k]}' $OUT > $OUT.tmp && mv $OUT.tmp $OUT; echo "$m: failed, previous $key kept" >&2
  else echo "$m: failed, no previous $key" >&2; fi; rm -f "$tmp"; done
echo "wrote $OUT ($(wc -c < $OUT | tr -d ' ') bytes)"
