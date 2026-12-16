#!/bin/zsh
# IMS AI forecast (owner, 2026-12-16): daily maximum and minimum temperature and maximum wind, 15 days, from the pictures on
# https://ims.gov.il/he/AIForecast (list: /he/ai_forecast, JSON {data: {run_time, maps: {TYPE: {DAY: path}}}}), read into a
# 0.025 degree grid by ims_ai_extract.py. Args: [out.json]  (default data/rainpic/ai.json)
DIR=${0:A:h}; ROOT=${DIR:h}; OUT=${1:-$ROOT/data/rainpic/ai.json}; W=$ROOT/data/rainpic/ai; mkdir -p $W ${OUT:h}
UA="Mozilla/5.0"
for try in 1 2 3; do curl -sfL -m 90 -A "$UA" -o $W/list.json "https://ims.gov.il/he/ai_forecast" && break; (( try < 3 )) && sleep 20; done
[[ -s $W/list.json ]] || { echo "ai: list download failed"; exit 1; }
rm -f $W/modelMap_*.png(N); n=0
for p in $(jq -r '.data.maps | (.["t2m-max"], .["t2m-min"], .["ws-max"]) | .[]' $W/list.json); do
  for try in 1 2 3; do curl -sf -m 60 -A "$UA" -o $W/${p:t} "https://ims.gov.il$p" && { n=$((n+1)); break }; sleep 3; done; done
(( n >= 9 )) || { echo "ai: only $n maps"; exit 1; }
python3 -I $DIR/ims_ai_extract.py $W $W/list.json > $OUT.tmp || { rm -f $OUT.tmp; echo "ai: could not read the maps"; exit 1; }
mv $OUT.tmp $OUT
echo "ai: run $(jq -r .run $OUT), $n maps, $(jq '.t|length' $OUT) days to $(jq -r '.t[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
