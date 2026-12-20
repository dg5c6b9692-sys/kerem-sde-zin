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
# 12 "HH:MM:SS DD/MM/YYYY" (sensor clock, UTC+3 all year: converted to real Israel time by fix()), 13 humidity %, 14 air C. DLI (mol/m2/day) = sum of the day's hourly mean light x 3600 / 1e6 (2026-12-05).
# CLOCK-RESET REPAIR (2026-12-20): now and then the station loses its clock for ~6 h 20 min and sends its readings dated
# "09:28:16 06/02/2106" with no epoch (8 times 3-17 Dec, 37 readings each; they were dropped and showed as night gaps).
# The readings keep their 10-minute rhythm and the server keeps them in order (a good row may sit between two parts of a
# block), so a block of N such rows is the N readings before the first good row E after it: E - 10 min x N ... E - 10 min.
# Used only when the gap before E (from the latest good row before it) is (N+1) x 10 min within 3 min; else dropped as before.
# Checked on 17 Dec: the block's end has the morning warm-up and battery charging, so the order is right in the large,
# but the server keeps same-time rows only ROUGHLY in order (light 132, 0, 99, 46 ... at dawn): repaired times are good to
# about +-1 h. Fine for daily means and cold units (the night rows are all alike); light at dawn may be an hour off.
REP="$OUT.rep.csv"
awk -F, -v OFS=, '
function dnum(y,m,d,  e,yo){ y-=(m<=2); e=int(y/400); yo=y-e*400; return e*146097+yo*365+int(yo/4)-int(yo/100)+int((153*(m+(m>2?-3:9))+2)/5)+d-1-719468 }
function sec(f,  a,t,d){ split(f,a," "); split(a[1],t,":"); split(a[2],d,"/"); return (dnum(d[3]+0,d[2]+0,d[1]+0)*86400)+t[1]*3600+t[2]*60+t[3] }
function txt(x,  dd,r,z,e,doe,yo,doy,mp,D,M,Y){ dd=int(x/86400); r=x-dd*86400
  z=dd+719468; e=int(z/146097); doe=z-e*146097; yo=int((doe-int(doe/1460)+int(doe/36524)-int(doe/146096))/365); doy=doe-(365*yo+int(yo/4)-int(yo/100)); mp=int((5*doy+2)/153)
  D=doy-int((153*mp+2)/5)+1; M=(mp<10)?mp+3:mp-9; Y=yo+e*400+(M<=2)
  return sprintf("%02d:%02d:%02d %02d/%02d/%04d",int(r/3600),int(r%3600/60),r%60,D,M,Y) }
{ L[NR]=$0; split($12,a," "); split(a[2],d,"/"); y=d[3]+0; B[NR]=(NR>1 && (y>2030)) ; if (NR>1 && !B[NR] && y>=2020) T[NR]=sec($12) }
END {
  for (i=2;i<=NR;i++) {
    if (!B[i] || done[i]) continue
    n=0; j=i; p=0; for (q=i-1;q>1;q--) if (q in T) { p=T[q]; break }
    while (j<=NR) {
      if (B[j]) { idx[++n]=j; j++; continue }
      if (j+1<=NR && B[j+1] && (j in T)) { if (T[j]>p) p=T[j]; j++; continue }
      break }
    for (k=1;k<=n;k++) done[idx[k]]=1
    if (!(j in T) || p==0) continue
    g=T[j]-p; if (g<(n+1)*600-180 || g>(n+1)*600+180) continue
    for (k=1;k<=n;k++) { split(L[idx[k]],c,","); c[12]=txt(T[j]-600*(n+1-k)); s=c[1]; for (m=2;m<=15;m++) s=s "," c[m]; L[idx[k]]=s; fixed++ }
  }
  for (i=1;i<=NR;i++) print L[i]
  if (fixed) printf "clock-reset rows given their times back: %d\n", fixed > "/dev/stderr"
}' "$F" > "$REP"
F="$REP"
awk -F, '
# Real time (owner, 2026-12-08): the sensor clock is fixed at UTC+3 (Israel summer time) all year, so in winter time it
# runs an hour ahead. fix() returns real Israel time: an hour less outside summer time (summer time = the Friday before
# the last Sunday of March 02:00 to the last Sunday of October 02:00). Checked against the CSV epoch column (always UTC+3).
function dnum(y,m,d,  e,yo){ y-=(m<=2); e=int(y/400); yo=y-e*400; return e*146097+yo*365+int(yo/4)-int(yo/100)+int((153*(m+(m>2?-3:9))+2)/5)+d-1-719468 }
function fix(y,m,d,h,mi,s,  x,dd,z,e,doe,yo,doy,mp,D,M,Y){
  x=dnum(y,m,d)*1440+h*60+mi
  if (!(y in S0)) { dd=dnum(y,3,31); S0[y]=(dd-(dd+4)%7-2)*1440+180; dd=dnum(y,10,31); S1[y]=(dd-(dd+4)%7)*1440+120 }
  if (x<S0[y] || x>=S1[y]) x-=60
  dd=int(x/1440); x-=dd*1440
  z=dd+719468; e=int(z/146097); doe=z-e*146097; yo=int((doe-int(doe/1460)+int(doe/36524)-int(doe/146096))/365); doy=doe-(365*yo+int(yo/4)-int(yo/100)); mp=int((5*doy+2)/153)
  D=doy-int((153*mp+2)/5)+1; M=(mp<10)?mp+3:mp-9; Y=yo+e*400+(M<=2)
  return sprintf("%04d-%02d-%02dT%02d:%02d:%02d",Y,M,D,int(x/60),x%60,s)
}
NR>1 {

  split($12,a," "); split(a[1],t,":"); split(a[2],d,"/"); if (d[3]>2030 || d[3]<2020) next
  s=fix(d[3]+0,d[2]+0,d[1]+0,t[1]+0,t[2]+0,t[3]+0); k=substr(s,1,13)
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
rm -f "$OUT.tmp" "$REP"
echo "Wrote $OUT: $(printf '%s' "$HOURS" | grep -o "\[\"20" | wc -l | tr -d " ") hours, $(printf '%s' "$DAYS" | grep -o "\[\"20" | wc -l | tr -d " ") days, $(printf '%s' "$CHILL" | grep -o "\[\"20" | wc -l | tr -d " ") chill days from $CHILL_START, latest $(printf '%s' "$LATEST" | cut -c1-120)"
