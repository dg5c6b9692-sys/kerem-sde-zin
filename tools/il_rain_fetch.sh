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
# the IMS list sometimes does not answer: 3 tries, 20 s apart
for try in 1 2 3; do curl -sfL -m 90 -A "$UA" -o $W/list.json "https://ims.gov.il/he/model_maps/M" && break; (( try < 3 )) && sleep 20; done
[[ -s $W/list.json ]] || { echo "$M: list download failed"; exit 1; }
jq -r --arg m "$M" '.. | strings | select(test("modelMap_" + $m + "_precip3hr_ilplus_[0-9]+_[0-9]+_[0-9]+\\.png$"))' $W/list.json | sort -u > $W/paths.txt
RUNS=($(sed -E 's/.*ilplus_([0-9]{12})_.*/\1/' $W/paths.txt | sort -ru))
(( ${#RUNS} )) || { echo "$M: no $M rain maps listed"; exit 1; }
# newest run first; take it when at least 28 of its maps download (one quick failed check used to skip a good run), else the next run
PICK=""
for r in $RUNS; do
  rm -f $W/modelMap_*.png(N); n=0
  for p in $(/usr/bin/grep "ilplus_${r}_" $W/paths.txt); do
    for try in 1 2 3; do curl -sf -m 60 -A "$UA" -o $W/${p:t} "https://ims.gov.il$p" && { n=$((n+1)); break }; sleep 3; done; done
  if (( n >= 28 )); then PICK=$r; break; fi
  echo "$M: run $r gave only $n maps, trying an older run" >&2
done
[[ -n $PICK ]] || { echo "$M: no run with enough maps"; exit 1; }
python3 -I $DIR/il_rain_extract.py $M $W $PICK > $OUT.tmp || { rm -f $OUT.tmp; echo "$M: could not read the maps"; exit 1; }
mv $OUT.tmp $OUT
echo "$M: run $(jq -r .run $OUT), $n maps, $(jq '.c3|length' $OUT) three-hour maps to $(jq -r '.t3[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
