#!/bin/zsh
# IMS ICON-IL rain, 3-hour maps out to 90 h (owner, 2026-12-15). Public IMS model maps, no token:
#   list  https://ims.gov.il/he/model_maps/M  (JSON; .data.all_run_times.icon = runs, newest first; picture paths inside)
#   maps  /sites/default/files/ims_data/map_images/model_maps/icon/modelMap_icon_precip3hr_ilplus_RUN_VALID_LEAD.png
# Takes the newest run that has all 30 maps (+3 .. +90 h), else the newest with any, reads them with icon_il_extract.py
# (Python standard library) and writes {run, lat0, lon0, step, ny, nx, t, c} like rain_picture_fetch.sh.
# Args: [out.json]
DIR=${0:A:h}; ROOT=${DIR:h}; OUT=${1:-$ROOT/data/rainpic/iconil.json}; W=$ROOT/data/rainpic/iconil; mkdir -p $W ${OUT:h}
UA="Mozilla/5.0"
curl -sfL -m 90 -A "$UA" -o $W/list.json "https://ims.gov.il/he/model_maps/M" || { echo "iconil: list download failed"; exit 1; }
jq -r '.. | strings | select(test("modelMap_icon_precip3hr_ilplus_[0-9]+_[0-9]+_[0-9]+\\.png$"))' $W/list.json | sort -u > $W/paths.txt
RUNS=($(sed -E 's/.*ilplus_([0-9]{12})_.*/\1/' $W/paths.txt | sort -ru))
(( ${#RUNS} )) || { echo "iconil: no ICON-IL rain maps listed"; exit 1; }
PICK=""
for r in $RUNS; do
  last=$(/usr/bin/grep "ilplus_${r}_" $W/paths.txt | /usr/bin/grep -c '_90\.png$')
  if (( last )) && curl -sfI -m 30 -A "$UA" -o /dev/null "https://ims.gov.il$(/usr/bin/grep "ilplus_${r}_.*_90\.png$" $W/paths.txt | head -1)"; then PICK=$r; break; fi
done
PICK=${PICK:-$RUNS[1]}
rm -f $W/modelMap_*.png(N)
n=0; for p in $(/usr/bin/grep "ilplus_${PICK}_" $W/paths.txt); do
  curl -sf -m 60 -A "$UA" -o $W/${p:t} "https://ims.gov.il$p" && n=$((n+1)); done
python3 -I $DIR/icon_il_extract.py $W $PICK > $OUT.tmp || { rm -f $OUT.tmp; echo "iconil: could not read the maps"; exit 1; }
mv $OUT.tmp $OUT
echo "iconil: run $(jq -r .run $OUT), $n maps, $(jq '.c|length' $OUT) six-hour windows to $(jq -r '.t[-1]' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
