#!/bin/zsh
# IMS COSMO-IL or ICON-IL rain, 3-hour maps out to 90 h (owner, 2026-12-15: ICON-IL added, then 3-hour steps for both).
# Public IMS model maps, no token:
#   list  https://ims.gov.il/he/model_maps/M  (JSON; .data.all_run_times.MODEL = runs, newest first; picture paths inside)
#   maps  /sites/default/files/ims_data/map_images/model_maps/MODEL/modelMap_MODEL_precip3hr_ilplus_RUN_VALID_LEAD.png
# Takes the newest run that has all 30 maps (+3 .. +90 h), else the newest with any, reads them with il_rain_extract.py
# (Python standard library) and writes {run, lat0, lon0, step, ny, nx, t3, c3} (see il_rain_extract.py).
# Args: MODEL (cosmo|icon) [out.json]
DIR=${0:A:h}; ROOT=${DIR:h}; M=${1:?cosmo or icon}; OUT=${2:-$ROOT/data/rainpic/${M}3.json}; W=$ROOT/data/rainpic/${M}3; mkdir -p $W ${OUT:h}
UA="Mozilla/5.0"
curl -sfL -m 90 -A "$UA" -o $W/list.json "https://ims.gov.il/he/model_maps/M" || { echo "$M: list download failed"; exit 1; }
jq -r --arg m "$M" '.. | strings | select(test("modelMap_" + $m + "_precip3hr_ilplus_[0-9]+_[0-9]+_[0-9]+\\.png$"))' $W/list.json | sort -u > $W/paths.txt
RUNS=($(sed -E 's/.*ilplus_([0-9]{12})_.*/\1/' $W/paths.txt | sort -ru))
(( ${#RUNS} )) || { echo "$M: no $M rain maps listed"; exit 1; }
PICK=""
for r in $RUNS; do
  last=$(/usr/bin/grep "ilplus_${r}_" $W/paths.txt | /usr/bin/grep -c '_90\.png$')
  if (( last )) && curl -sfI -m 30 -A "$UA" -o /dev/null "https://ims.gov.il$(/usr/bin/grep "ilplus_${r}_.*_90\.png$" $W/paths.txt | head -1)"; then PICK=$r; break; fi
done
PICK=${PICK:-$RUNS[1]}
rm -f $W/modelMap_*.png(N)
n=0; for p in $(/usr/bin/grep "ilplus_${PICK}_" $W/paths.txt); do
  curl -sf -m 60 -A "$UA" -o $W/${p:t} "https://ims.gov.il$p" && n=$((n+1)); done
python3 -I $DIR/il_rain_extract.py $M $W $PICK > $OUT.tmp || { rm -f $OUT.tmp; echo "$M: could not read the maps"; exit 1; }
mv $OUT.tmp $OUT
echo "$M: run $(jq -r .run $OUT), $n maps, $(jq '.c3|length' $OUT) three-hour maps to $(jq -r '.t3[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
