#!/bin/zsh
# The three IMS temperature models (COSMO-IL, ICON-IL, ECMWF-IL) at once, in parallel -> {cos, icn, ecm} (owner, 2026-12-23).
# A model that fails is left out (the page then has no button for it). Args: [out.json]
DIR=${0:A:h}; ROOT=${DIR:h}; OUT=${1:-$ROOT/data/rainpic/tims.json}; T=$(mktemp -d)
for m in cosmo icon ifs; do zsh $DIR/il_temp_fetch.sh $m $T/$m.json >&2 & done; wait
jq -n --slurpfile a <(cat $T/cosmo.json 2>/dev/null || echo null) --slurpfile b <(cat $T/icon.json 2>/dev/null || echo null) --slurpfile c <(cat $T/ifs.json 2>/dev/null || echo null) \
  '{cos: $a[0], icn: $b[0], ecm: $c[0]} | with_entries(select(.value != null))' -c > $OUT.tmp
rm -rf $T
[[ $(jq 'length' $OUT.tmp) -ge 1 ]] || { rm -f $OUT.tmp; echo "tims: no temperature model read"; exit 1; }
mv $OUT.tmp $OUT; echo "tims: $(jq -r 'keys|join(", ")' $OUT), $(wc -c < $OUT | tr -d ' ') bytes"
