#!/bin/zsh
# IMS 6-hour rain pictures -> numbers (owner, 2026-12-14: "convert each map to numbers and use it on our model").
#   cosmo: c3RainForecast.png  (IMS COSMO, 15 panels, +6 .. +90 h)
#   ec:    ecRainForecast.png  (IMS ECMWF, 20 panels, +6 .. +120 h)
# Downloads the picture (public, no token), reads it in off-screen WebKit (rain_picture_extract.js via page_snapshot.js)
# and writes {run, lat0, lon0, step, ny, nx, t:[local valid times], c:[grid strings]}.
# Panel n is valid at run + 6n h (the panel label is its valid time). The run is not read from the picture's title:
# it is the picture's Last-Modified minus 6 h, rounded down to 6 h (COSMO 06Z run was modified 13:50Z, ECMWF 00Z at 07:10Z;
# checked 2026-12-14 against ICON and IFS timing, which fit only this way).
# Args: MODEL (cosmo|ec) [out.json]
DIR=${0:A:h}; ROOT=${DIR:h}; M=${1:?cosmo or ec}; OUT=${2:-$ROOT/data/rainpic/$M.json}; W=$ROOT/data/rainpic/$M; mkdir -p $W ${OUT:h}
case $M in
  cosmo) URL="https://ims.gov.il/sites/default/files/ims_data/map_images/c3RainForecast/c3RainForecast.png"
         CFG='{"T":[221,621,1021,1421,1821],"L":[19,219,419,619],"FW":165,"FH":363}';;
  ec)    URL="https://ims.gov.il/sites/default/files/ims_data/map_images/ecRainForecast/ecRainForecast.png"
         CFG='{"T":[220,620,1020,1420,1820],"L":[32,232,432,632],"FW":166,"FH":364}';;
  *) echo "unknown model $M"; exit 1;;
esac
curl -sf -m 60 -A "Mozilla/5.0" -D $W/hdr.txt -o $W/pic.png "$URL" || { echo "$M: download failed"; exit 1; }
LM=$(grep -i '^last-modified:' $W/hdr.txt | cut -d' ' -f2- | tr -d '\r')
[[ -n $LM ]] || { echo "$M: no Last-Modified"; exit 1; }
if ! command -v osascript >/dev/null; then
  # Linux (the GitHub job): the same reader in Python, standard library only
  python3 -I $DIR/rain_picture_extract.py "$CFG" $W/pic.png "$LM" > $OUT || { echo "$M: could not read the picture"; exit 1; }
  echo "$M: run $(jq -r .run $OUT), $(jq '.c|length' $OUT) panels, $(wc -c < $OUT | tr -d ' ') bytes"; exit 0
fi
LMS=$(date -j -u -f "%a, %d %b %Y %H:%M:%S GMT" "$LM" +%s) || { echo "$M: bad Last-Modified"; exit 1; }
RUN=$(( (LMS - 21600) / 21600 * 21600 ))
{ printf '<html><body><img id=i src="data:image/png;base64,'; base64 -i $W/pic.png | tr -d '\n'; printf '"></body></html>'; } > $W/page.html
osascript -l JavaScript $DIR/page_snapshot.js "file://$W/page.html" $W/snap.png 6 "window.CFG=$CFG;$(cat $DIR/rain_picture_extract.js)" "" 900 900 2>/dev/null | sed 's/ snap ok$//' > $W/raw.json
jq -e '.[0]|fromjson' $W/raw.json > $W/grid.json 2>/dev/null || { echo "$M: could not read the picture: $(head -c 200 $W/raw.json)"; exit 1; }
N=$(jq '.panels' $W/grid.json)
T=$(for i in $(seq 1 $N); do TZ=Asia/Jerusalem date -r $(( RUN + i*21600 )) "+%Y-%m-%d %H:%M:%S"; done | jq -R . | jq -s -c .)
RS=$(date -u -r $RUN "+%Y-%m-%d %HZ")
jq -c --arg run "$RS" --argjson t "$T" '{run:$run,lat0,lon0,step,ny,nx,t:$t,c}' $W/grid.json > $OUT
echo "$M: run $RS, $N panels, $(wc -c < $OUT | tr -d ' ') bytes"
