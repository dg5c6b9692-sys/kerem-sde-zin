"""IMS COSMO-IL / ICON-IL / ECMWF-IL 2 m temperature maps -> temperature grids (owner, 2026-12-23: "1+2" = IMS maps with smoothing
plus exact hourly models; Meged's feed was read from weather1.live pictures, so it is not used).
Input: modelMap_MODEL_temp2wind10_ilplus_RUN_VALID_LEAD.png (800 x 618, the same frame as the rain maps; geometry in il_rain_extract.py).
Colours = the IMS colour bar "temp2wind10" (https://ims.gov.il/he/color_bars/0): 4 degree bands, each colour = the band from MARK to MARK+4.
Grey wind barbs, red contours (every 4 degrees), black coast and city markers are not bands: such a pixel takes the most common band
within 1-3 px. Smoothing: inside a band the value is MARK + 4 * dd / (dd + du), dd / du = distance (chamfer, in cells) to the nearest
lower / higher band minus half a cell (= the distance to the contour); a side with no other band within 20 cells counts as 20.
So a point halfway between the 16 and 20 lines reads about 18. Read on a 0.025 degree grid, written on 0.05 degree (2 x 2 mean).
Output {run, lat0, lon0, step, ny, nx, t:[local valid times], c:[one string per time: a char per cell = chr(58 + whole degrees),
-10..50, '!' = none; run-length coded like the rain maps: a run of 4+ equal chars is CHAR~COUNT.]}
Usage: python3 -I il_temp_extract.py MODEL FOLDER RUN(YYYYMMDDHHMM) > out.json  (needs rain_picture_extract.py beside it)"""
import sys, os, json, math, glob
from datetime import datetime, timezone, timedelta
from zoneinfo import ZoneInfo

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, 'rain_picture_extract.py')).read().replace('\nmain()\n', '\n')
ns = {'__name__': 'rpe'}
exec(src, ns)
read_png = ns['read_png']

# IMS colour bar temp2wind10 (mark = lower edge of the band, degrees C)
BAR = [(48, 'FF676E'), (44, 'FF8669'), (40, 'FFA66A'), (36, 'FFC36A'), (32, 'FFE269'), (28, 'FFFF69'), (24, 'E2FF69'), (20, 'C3FF69'),
       (16, 'A6FF69'), (12, '88FE69'), (8, '69FF6A'), (4, '68E887'), (0, '68D2A4'), (-4, '68BBC3'), (-8, '67A3E1'), (-12, '6A8DFF')]
LEG = [(m, tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))) for m, h in BAR]
S, LO0, MY0 = 57.2, 25.02629075, 38.50208108
LAT0, LON0, ST, NY, NX = 29.0, 33.0, 0.025, 220, 120
CAP = 20.0


def mercy(la):
    return math.degrees(math.log(math.tan(math.pi / 4 + math.radians(la) / 2)))


def read_map(path):
    w, h, d = read_png(path)
    if (w, h) != (800, 618):
        raise SystemExit('%s: size %dx%d' % (path, w, h))

    def cls(x, y):
        if x < 0 or y < 0 or x >= w or y >= h:
            return None
        o = (y * w + x) * 3
        r, g, b = d[o], d[o + 1], d[o + 2]
        bd, bm = 1e9, None
        for m, (pr, pg, pb) in LEG:
            e = (pr - r) ** 2 + (pg - g) ** 2 + (pb - b) ** 2
            if e < bd:
                bd, bm = e, m
        return bm if bd < 300 else None

    band = []
    for j in range(NY):
        y = int(round((MY0 - mercy(LAT0 + (j + .5) * ST)) * S))
        for i in range(NX):
            x = int(round((LON0 + (i + .5) * ST - LO0) * S))
            m = cls(x, y)
            if m is None:
                for r in (1, 2, 3):
                    cnt = {}
                    for dy in range(-r, r + 1):
                        for dx in range(-r, r + 1):
                            q = cls(x + dx, y + dy)
                            if q is not None:
                                cnt[q] = cnt.get(q, 0) + 1
                    if cnt:
                        m = max(sorted(cnt), key=lambda z: cnt[z])
                        break
            band.append(m)
    return band


def chamfer(mask):
    """distance (in cells, 3-4 chamfer / 3) from every cell to the nearest cell where mask is True"""
    INF = 1e9
    dd = [0.0 if mk else INF for mk in mask]
    for j in range(NY):
        for i in range(NX):
            k = j * NX + i; v = dd[k]
            if v == 0: continue
            if i > 0: v = min(v, dd[k - 1] + 3)
            if j > 0:
                v = min(v, dd[k - NX] + 3)
                if i > 0: v = min(v, dd[k - NX - 1] + 4)
                if i < NX - 1: v = min(v, dd[k - NX + 1] + 4)
            dd[k] = v
    for j in range(NY - 1, -1, -1):
        for i in range(NX - 1, -1, -1):
            k = j * NX + i; v = dd[k]
            if v == 0: continue
            if i < NX - 1: v = min(v, dd[k + 1] + 3)
            if j < NY - 1:
                v = min(v, dd[k + NX] + 3)
                if i < NX - 1: v = min(v, dd[k + NX + 1] + 4)
                if i > 0: v = min(v, dd[k + NX - 1] + 4)
            dd[k] = v
    return [x / 3 for x in dd]


def smooth(band):
    marks = sorted(set(m for m in band if m is not None))
    val = [None] * len(band)
    up, dn = {}, {}
    for m in marks:
        up[m] = chamfer([b is not None and b > m for b in band])
        dn[m] = chamfer([b is not None and b < m for b in band])
    for k, m in enumerate(band):
        if m is None: continue
        du = min(CAP, up[m][k] - .5); dl = min(CAP, dn[m][k] - .5)
        du = max(du, .05); dl = max(dl, .05)
        val[k] = m + 4 * dl / (dl + du)
    return val


def down2(val):
    out = []
    for j in range(0, NY, 2):
        for i in range(0, NX, 2):
            q = [val[(j + a) * NX + i + b] for a in (0, 1) for b in (0, 1)]
            q = [x for x in q if x is not None]
            out.append(sum(q) / len(q) if q else None)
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


def enc(v):
    return '!' if v is None else chr(58 + max(-10, min(50, int(round(v)))))


def main():
    model, folder, run = sys.argv[1], sys.argv[2], sys.argv[3]
    files = {}
    for p in glob.glob(os.path.join(folder, 'modelMap_%s_temp2wind10_ilplus_%s_*.png' % (model, run))):
        files[int(p.rsplit('_', 1)[1][:-4])] = p
    r0 = datetime.strptime(run, '%Y%m%d%H%M').replace(tzinfo=timezone.utc)
    tz = ZoneInfo('Asia/Jerusalem')
    t, c = [], []
    for lead in sorted(files):
        c.append(rle(''.join(enc(v) for v in down2(smooth(read_map(files[lead]))))))
        t.append((r0 + timedelta(hours=lead)).astimezone(tz).strftime('%Y-%m-%d %H:%M:%S'))
    if not c:
        raise SystemExit('no temperature map for run %s in %s' % (run, folder))
    st2 = ST * 2
    json.dump({'run': r0.strftime('%Y-%m-%d %HZ'), 'lat0': LAT0 + st2 / 2, 'lon0': LON0 + st2 / 2, 'step': st2,
               'ny': NY // 2, 'nx': NX // 2, 't': t, 'c': c}, sys.stdout, separators=(',', ':'))
    print('%s temperature: %d maps, run %s' % (model, len(c), run), file=sys.stderr)


if __name__ == '__main__' or True:
    main()
