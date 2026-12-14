"""IMS COSMO-IL / ICON-IL 3-hour rain maps -> 3-hour rain grids (owner, 2026-12-15: ICON-IL "for 90 hours", then "yes" to
3-hour time steps for COSMO-IL and ICON-IL). Input: a folder with IMS model-map pictures
modelMap_MODEL_precip3hr_ilplus_RUN_VALID_LEAD.png (800 x 618, no legend; COSMO and ICON use the identical frame, checked).
Map geometry (fitted 2026-12-15 on city markers and by matching the coastlines of the IMS COSMO picture, 1-3 px = 2-5 km over Israel):
  Mercator, x = (lon - 25.02629) * 57.2, y = (38.50208 - mercY(lat)) * 57.2, mercY in degrees.
Colours = the IMS rain legend of c3RainForecast.png (0.1 0.5 1 3 5 10 15 20 30 40 60 80 100 150 200 mm); checked by summing
the IMS IFS 3-hour maps of the same frame in pairs against the IMS ECMWF 6-hour picture: means within 3-8 %, 99 % of wet cells
within one step. Output: {run, lat0, lon0, step, ny, nx, t3:[local valid end times, every 3 h], c3:[220 x 120 legend steps
'0'..'>', run-length coded: a run of 4+ equal chars is written CHAR~COUNT.]}; the page decodes it and adds pairs into 6-hour
windows itself (step middles summed, put back into the legend steps).
Usage: python3 -I il_rain_extract.py MODEL(cosmo|icon) FOLDER RUN(YYYYMMDDHHMM) > out.json  (needs rain_picture_extract.py beside it)
"""
import sys, os, json, math, glob
from datetime import datetime, timezone, timedelta
from zoneinfo import ZoneInfo

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, 'rain_picture_extract.py')).read().replace('\nmain()\n', '\n')
ns = {'__name__': 'rpe'}
exec(src, ns)
read_png = ns['read_png']

LEG = [(2, 233, 229), (2, 155, 240), (2, 1, 241), (2, 244, 2), (0, 196, 2), (2, 139, 2), (250, 245, 1), (228, 187, 0),
       (248, 148, 2), (248, 5, 2), (209, 4, 2), (182, 6, 4), (246, 2, 249), (152, 82, 198)]
TH = [0.1, 0.5, 1, 3, 5, 10, 15, 20, 30, 40, 60, 80, 100, 150, 200]
CRV = [0, .3, .75, 2, 4, 7, 12, 17, 25, 35, 50, 70, 90, 125, 175]
S, LO0, MY0 = 57.2, 25.02629075, 38.50208108
LAT0, LON0, ST, NY, NX = 29.0, 33.0, 0.025, 220, 120


def mercy(la):
    return math.degrees(math.log(math.tan(math.pi / 4 + math.radians(la) / 2)))


def read_map(path):
    w, h, d = read_png(path)
    if (w, h) != (800, 618):
        raise SystemExit('%s: size %dx%d' % (path, w, h))

    def cls(x, y):
        if x < 0 or y < 0 or x >= w or y >= h:
            return -1
        o = (y * w + x) * 3
        r, g, b = d[o], d[o + 1], d[o + 2]
        if max(r, g, b) - min(r, g, b) < 25:
            # white sea or grey land = no rain; dark grey/black = a line or a city marker
            return 0 if r > 150 else -1
        bd, bk = 1e9, -1
        for k, (pr, pg, pb) in enumerate(LEG):
            e = (pr - r) ** 2 + (pg - g) ** 2 + (pb - b) ** 2
            if e < bd:
                bd, bk = e, k
        return bk + 1 if bd < 2500 else -1

    out = []
    for j in range(NY):
        y = int(round((MY0 - mercy(LAT0 + (j + .5) * ST)) * S))
        for i in range(NX):
            x = int(round((LON0 + (i + .5) * ST - LO0) * S))
            k = cls(x, y)
            if k < 0:
                for r in (1, 2, 3):
                    cnt = {}
                    for dy in range(-r, r + 1):
                        for dx in range(-r, r + 1):
                            q = cls(x + dx, y + dy)
                            if q >= 0:
                                cnt[q] = cnt.get(q, 0) + 1
                    if cnt:
                        k = max(sorted(cnt), key=lambda z: cnt[z])
                        break
                if k < 0:
                    k = 0
            out.append(k)
    return out


def rle(s):
    out, i = [], 0
    while i < len(s):
        j = i
        while j < len(s) and s[j] == s[i]:
            j += 1
        out.append(s[i] + '~' + str(j - i) + '.' if j - i >= 4 else s[i] * (j - i))
        i = j
    return ''.join(out)


def main():
    model, folder, run = sys.argv[1], sys.argv[2], sys.argv[3]
    files = {}
    for p in glob.glob(os.path.join(folder, 'modelMap_%s_precip3hr_ilplus_%s_*.png' % (model, run))):
        files[int(p.rsplit('_', 1)[1][:-4])] = p
    r0 = datetime.strptime(run, '%Y%m%d%H%M').replace(tzinfo=timezone.utc)
    tz = ZoneInfo('Asia/Jerusalem')
    t, c = [], []
    n = 1
    while 3 * n in files:
        c.append(rle(''.join(chr(48 + k) for k in read_map(files[3 * n]))))
        t.append((r0 + timedelta(hours=3 * n)).astimezone(tz).strftime('%Y-%m-%d %H:%M:%S'))
        n += 1
    if not c:
        raise SystemExit('no 3-hour map for run %s in %s' % (run, folder))
    json.dump({'run': r0.strftime('%Y-%m-%d %HZ'), 'lat0': LAT0 + ST / 2, 'lon0': LON0 + ST / 2, 'step': ST,
               'ny': NY, 'nx': NX, 't3': t, 'c3': c}, sys.stdout, separators=(',', ':'))
    print('%s: %d three-hour maps, run %s' % (model, len(c), run), file=sys.stderr)


main()
