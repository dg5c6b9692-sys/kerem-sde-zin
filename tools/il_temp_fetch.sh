#!/bin/zsh
# IMS COSMO-IL, ICON-IL or ECMWF-IL 2 m temperature, 3-hour maps out to +90 h (owner, 2026-12-23: "1+2").
# Public IMS model maps, no token: list https://ims.gov.il/he/model_maps/M (JSON), maps
#   /sites/default/files/ims_data/map_images/model_maps/MODEL/modelMap_MODEL_temp2wind10_ilplus_RUN_VALID_LEAD.png
# Newest run with at least 28 of its 30 maps, read by il_temp_extract.py (4 degree IMS colour bands, smoothed between the contours).
# Args: MODEL (cosmo|icon|ifs) [out.json]
DIR=${0:A:h}; ROOT=${DIR:h}; M=${1:?cosmo, icon or ifs}; OUT=${2:-$ROOT/data/rainpic/t_$M.json}; W=$ROOT/data/rainpic/t_$M; mkdir -p $W ${OUT:h}
UA="Mozilla/5.0"
for try in 1 2 3; do curl -sfL -m 90 -A "$UA" -o $W/list.json "https://ims.gov.il/he/model_maps/M" && break; (( try < 3 )) && sleep 20; done
[[ -s $W/list.json ]] || { echo "t_$M: list download failed"; exit 1; }
jq -r --arg m "$M" '.. | strings | select(test("modelMap_" + $m + "_temp2wind10_ilplus_[0-9]+_[0-9]+_[0-9]+\\.png$"))' $W/list.json | sort -u > $W/paths.txt
RUNS=($(sed -E 's/.*ilplus_([0-9]{12})_.*/\1/' $W/paths.txt | sort -ru))
(( ${#RUNS} )) || { echo "t_$M: no temperature maps listed"; exit 1; }
PICK=""
for r in $RUNS; do
  rm -f $W/modelMap_*.png(N); n=0
  for p in $(/usr/bin/grep "ilplus_${r}_" $W/paths.txt); do
    for try in 1 2 3; do curl -sf -m 60 -A "$UA" -o $W/${p:t} "https://ims.gov.il$p" && { n=$((n+1)); break }; sleep 3; done; done
  if (( n >= 28 )); then PICK=$r; break; fi
  echo "t_$M: run $r gave only $n maps, trying an older run" >&2
done
[[ -n $PICK ]] || { echo "t_$M: no run with enough maps"; exit 1; }
python3 -I $DIR/il_temp_extract.py $M $W $PICK > $OUT.tmp || { rm -f $OUT.tmp; echo "t_$M: could not read the maps"; exit 1; }
mv $OUT.tmp $OUT
echo "t_$M: run $(jq -r .run $OUT), $n maps to $(jq -r '.t[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
