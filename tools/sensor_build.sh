#!/usr/bin/env bash
# Builds the sensor JSON the Kerem Sde Zin apps read, from the sensor CSV. Plain bash + awk, so the same file runs on
# this Mac (via sensor_json.sh) and on GitHub's servers (web/tools/sensor_build.sh is a copy: keep them identical).
# Usage: sensor_build.sh <sensor.csv> <out.json>      CHILL_START=YYYY-MM-DD (default 2026-11-01)
# Output: latest reading, hourly means for the last 30 days, daily means for the whole record ("days", same columns plus the day's light total DLI), and per day from CHILL_START: Utah units, hours < 7.2 C,
# chill portions, hours with data, air min/max, hours > 18 C. Filters: clock-reset years (> 2030) dropped; soil values
# only when VWC > 5.
set -e
F="$1"; OUT="$2"
[ -f "$F" ] && [ -n "$OUT" ] || { echo "usage: sensor_build.sh <sensor.csv> <out.json>" >&2; exit 2; }
# columns: 3 PAR1_cal and 5 PAR2_cal light (umol/m2/s; their mean is the light value), 8 PoreEC uS/cm, 9 TDR_ST soil C, 10 TDR_VWC %, 11 battery_voltage V,
# 12 "HH:MM:SS DD/MM/YYYY", 13 humidity %, 14 air C. DLI (mol/m2/day) = sum of the day's hourly mean light x 3600 / 1e6 (2026-12-05).
awk -F, 'NR>1 {
  split($12,a," "); split(a[1],t,":"); split(a[2],d,"/"); if (d[3]>2030 || d[3]<2020) next
  k=sprintf("%04d-%02d-%02dT%02d",d[3],d[2],d[1],t[1]); s=k sprintf(":%02d:%02d",t[2],t[3])
  na[k]++; at[k]+=$14; rh[k]+=$13; pa[k]+=($3+$5)/2; bv[k]+=$11
  if ($10>5) { ns[k]++; vw[k]+=$10; st[k]+=$9; ec[k]+=$8 }
  dk=substr(k,1,10); dn[dk]++; dat[dk]+=$14; drh[dk]+=$13; dpa[dk]+=($3+$5)/2; dbv[dk]+=$11; if ($10>5) { dns[dk]++; dvw[dk]+=$10; dst[dk]+=$9; dec[dk]+=$8 }
  if (s>last) { last=s; L=sprintf("{\"t\":\"%s\",\"air\":%.2f,\"rh\":%.1f,\"vwc\":%s,\"soil\":%s,\"ec\":%s}", s,$14,$13, ($10>5)?sprintf("%.2f",$10):"null", ($10>5)?sprintf("%.2f",$9):"null", ($10>5)?sprintf("%.3f",$8/1000):"null"); L=substr(L,1,length(L)-1) sprintf(",\"par\":%.0f,\"bat\":%.2f}",($3+$5)/2,$11) }
}
END {
  print "L\t" L
  for (k in na) printf "H\t%s\t[\"%s\",%.2f,%.1f,%s,%s,%s,%.0f,%.2f]\n", k, k, at[k]/na[k], rh[k]/na[k], (k in ns)?sprintf("%.2f",vw[k]/ns[k]):"null", (k in ns)?sprintf("%.2f",st[k]/ns[k]):"null", (k in ns)?sprintf("%.3f",ec[k]/ns[k]/1000):"null", pa[k]/na[k], bv[k]/na[k]
  for (k in na) dli[substr(k,1,10)]+=pa[k]/na[k]*0.0036
  for (k in na) printf "A\t%s\t%.3f\n", k, at[k]/na[k]
  for (k in dn) printf "D\t%s\t[\"%s\",%.2f,%.1f,%s,%s,%s,%.0f,%.2f,%.2f]\n", k, k, dat[k]/dn[k], drh[k]/dn[k], (k in dns)?sprintf("%.2f",dvw[k]/dns[k]):"null", (k in dns)?sprintf("%.2f",dst[k]/dns[k]):"null", (k in dns)?sprintf("%.3f",dec[k]/dns[k]/1000):"null", dpa[k]/dn[k], dbv[k]/dn[k], dli[k]+0
}' "$F" > "$OUT.tmp"
LATEST=$(grep '^L' "$OUT.tmp" | cut -f2)
HOURS=$(grep '^H' "$OUT.tmp" | sort -k2 | tail -n 720 | cut -f3 | paste -sd, -)
DAYS=$(grep '^D' "$OUT.tmp" | sort -k2 | cut -f3 | paste -sd, -)
# Chill for the 2026-27 dormant season from hourly mean air temperature, per day from CHILL_START:
# Utah units (Richardson 1974), cold hours (air below 7.2 C), hours above 18 C (the owner nets them per day: cold - warm, not below 0) and chill portions (Dynamic model, Fishman & Erez 1987).
CHILL_START=${CHILL_START:-2026-11-01}
CHILL=$(grep '^A' "$OUT.tmp" | sort -k2 | awk -F'\t' -v s="$CHILL_START" '
  BEGIN { e0=4153.5; e1=12888.8; a0=139500; a1=2.567e18; slp=1.6; tetmlt=277; aa=a0/a1; ee=e1-e0; ie=0 }
  substr($2,1,10) >= s {
    T=$3+0; d=substr($2,1,10)
    u = (T<=1.4)?0:(T<=2.4)?0.5:(T<=9.1)?1:(T<=12.4)?0.5:(T<=15.9)?0:(T<=18)?-0.5:-1
    TK=T+273; ftm=slp*tetmlt*(TK-tetmlt)/TK; sr=exp(ftm); xi=sr/(1+sr); xs=aa*exp(ee/TK); ak1=a1*exp(-e1/TK)
    is=xs-(xs-ie)*exp(-ak1); if (is<1) { de=0; ie=is } else { de=is*xi; ie=is-de }
    if (!(d in n)) ord[++nd]=d
    n[d]++; U[d]+=u; C[d]+=(T<7.2); W[d]+=(T>18); P[d]+=de
    if (!(d in mn)||T<mn[d]) mn[d]=T; if (!(d in mx)||T>mx[d]) mx[d]=T }
  END { for (i=1;i<=nd;i++) { d=ord[i]; printf "%s[\"%s\",%.1f,%d,%.3f,%d,%.1f,%.1f,%d]", (i>1?",":""), d, U[d], C[d], P[d], n[d], mn[d], mx[d], W[d]+0 } }')
printf '{"updated":"%s","latest":%s,"cols":["hour","air_C","rh_pct","vwc_pct","soil_C","pore_ec_dSm","par_umol","battery_V"],"day_cols_extra":["dli_mol"],"hours":[%s],"days":[%s],"chill":{"start":"%s","cols":["day","utah_units","chill_hours","chill_portions","hours_with_data","air_min_C","air_max_C","hours_above_18C"],"days":[%s]}}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$LATEST" "$HOURS" "$DAYS" "$CHILL_START" "$CHILL" > "$OUT"
rm -f "$OUT.tmp"
echo "Wrote $OUT: $(printf '%s' "$HOURS" | grep -o "\[\"20" | wc -l | tr -d " ") hours, $(printf '%s' "$DAYS" | grep -o "\[\"20" | wc -l | tr -d " ") days, $(printf '%s' "$CHILL" | grep -o "\[\"20" | wc -l | tr -d " ") chill days from $CHILL_START, latest $(printf '%s' "$LATEST" | cut -c1-120)"
