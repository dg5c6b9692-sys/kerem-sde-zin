#!/usr/bin/env python3
"""Archive of the rain FORECASTS at the IMS stations (owner, 2026-12-17: "yes" to storing every forecast and the measured rain,
to later learn how much to trust each model and build our own blend; scripts/ims_rain_obs.sh stores the measured side).

Reads forecast.json (forecast_map_fetch.sh) and the IMS station list, takes each rain model's value at every station
(nearest grid cell) and appends one line per model, run and forecast time to ARCHIVE/YYYY-MM.csv:
    model,run,valid,hours,v1,v2,...   (v in mm in that window, in the station order of ARCHIVE/stations.csv; empty = outside the model)
Models: cosmo / ifsil / iconil = IMS COSMO-IL, ECMWF-IL, ICON-IL 3-hour maps read from pictures (a value is the MIDDLE of its IMS
colour step, as on the map); iconeu = DWD ICON-EU, ecmh = ECMWF IFS 9 km, arpege = Meteo-France ARPEGE, 1 hour, exact. A run already stored (ARCHIVE/runs.txt) is skipped, so running
it every 6 hours stores each run once. valid = END of the window, Israel local time as in forecast.json.
Args: forecast.json stations.json ARCHIVE_dir.  Python standard library only (GitHub job and Mac)."""
import json, os, re, sys

CRV = [0, .3, .75, 2, 4, 7, 12, 17, 25, 35, 50, 70, 90, 125, 175]

def main(fc_path, st_path, adir):
    D = json.load(open(fc_path))
    os.makedirs(adir, exist_ok=True)
    # fixed station order: the first run writes stations.csv, later runs reuse it (new stations are added at the end)
    sp = os.path.join(adir, 'stations.csv')
    order = []
    if os.path.exists(sp):
        order = [l.split(',')[0] for l in open(sp).read().splitlines()[1:] if l]
    S = {str(s['id']): s for s in json.load(open(st_path))}
    add = [i for i in sorted(S, key=int) if i not in order]
    if add or not os.path.exists(sp):
        order += add
        with open(sp, 'w') as f:
            f.write('id,name,lat,lon\n' + ''.join('%s,%s,%s,%s\n' % (i, S[i]['n'].replace(',', ' '), S[i]['lat'], S[i]['lon']) for i in order if i in S))
    pts = [(S[i]['lat'], S[i]['lon']) if i in S else None for i in order]

    rp = os.path.join(adir, 'runs.txt')
    done = set(open(rp).read().split('\n')) if os.path.exists(rp) else set()
    out, new_runs = [], []

    def cell(G, lat, lon):
        j = int((lat - G['lat0']) / G['step'] + .5); i = int((lon - G['lon0']) / G['step'] + .5)
        return None if i < 0 or j < 0 or i >= G['nx'] or j >= G['ny'] else j * G['nx'] + i

    for key in ('cosmo', 'ifsil', 'iconil'):
        C = D.get(key)
        if not C or not C.get('c3'): continue
        run = C.get('run', '')
        if key + ' ' + run in done: continue
        idx = [cell(C, *p) if p else None for p in pts]
        for t, s in zip(C['t3'], C['c3']):
            g = re.sub(r'(.)~(\d+)\.', lambda m: m.group(1) * int(m.group(2)), s)
            vals = ['' if k is None or k >= len(g) else ('%g' % CRV[ord(g[k]) - 48] if 0 <= ord(g[k]) - 48 < len(CRV) else '') for k in idx]
            out.append('%s,%s,%s,3,%s' % (key, run, t[:16], ','.join(vals)))
        new_runs.append(key + ' ' + run)

    # hourly models (ICON-EU; since 2026-12-20 also ECMWF IFS 9 km and ARPEGE), all in the hourly_rain_fetch.sh format
    for key in ('iconeu', 'ecmh', 'arpege'):
        E = D.get(key)
        if not (E and E.get('v')):
            continue
        run = E.get('made', '')
        if key + ' ' + run in done:
            continue
        idx = [cell(E, *p) if p else None for p in pts]
        n = E['nx'] * E['ny']
        for t, s in zip(E['t'], E['v']):
            if s is None:
                continue
            a = s.split(',') if s else [''] * n
            vals = []
            for k in idx:
                if k is None: vals.append('')
                else:
                    x = a[k] if k < len(a) else ''
                    vals.append('' if x == 'x' else ('%g' % (int(x) / 10) if x else '0'))
            out.append('%s,%s,%s,1,%s' % (key, run, t[:16], ','.join(vals)))
        new_runs.append(key + ' ' + run)

    by_month = {}
    for l in out:
        by_month.setdefault(l.split(',')[2][:7], []).append(l)
    for m, ls in by_month.items():
        p = os.path.join(adir, m + '.csv')
        new = not os.path.exists(p)
        with open(p, 'a') as f:
            if new: f.write('model,run,valid,hours,values in the order of stations.csv (mm; empty = outside the model)\n')
            f.write('\n'.join(ls) + '\n')
    if new_runs:
        with open(rp, 'a') as f: f.write('\n'.join(new_runs) + '\n')
    print('forecast archive: %d lines, new runs: %s' % (len(out), ', '.join(new_runs) or 'none'))

if __name__ == '__main__':
    main(*sys.argv[1:4])
