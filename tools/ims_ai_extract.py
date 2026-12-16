"""IMS AI forecast (ims.gov.il/he/AIForecast, owner 2026-12-16): daily maps of maximum and minimum 2 m temperature and maximum
wind speed, 15 days, one run a day (00Z). The maps are pictures only (437 x 803 PNG, no legend), so each 0.025 degree cell takes the
colour step of the pixel under it, the same way as the rain maps (il_rain_extract.py). Contour lines, wind barbs, borders and coasts
are not legend colours: such a cell takes the most common legend step within 1-3 px.

Map position, fitted on the frame and on Rafah coast, Eilat gulf head, the Kinneret, the Dead Sea and the Lebanon border (residuals 1-3 px, 1-2 km):
  x = 4 + (lon - 33.5) * 143          (33.5 - 36.5 E)
  y = 4952.87 - 136.89 * M(lat)       M = Mercator y in degrees = degrees(ln tan(45 + lat/2))
Colour steps = the IMS colour bars "t2m" (2 degree steps) and "wind" (km/h), from https://ims.gov.il/he/color_bars/0.

Usage: python3 -I ims_ai_extract.py FOLDER list.json > out.json   (needs rain_picture_extract.py beside it)
Output: {run, lat0, lon0, step, ny, nx, t:[days], c:{tx:[...], tn:[...], wx:[...]}, v:{tx:[values], ...}}
        one string per day, a character per cell: chr(48 + step), '/' = no value; runs of 4+ equal chars written CHAR ~ COUNT .
"""
import sys, os, json, math, collections

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, 'rain_picture_extract.py')).read().replace('\nmain()\n', '\n')
ns = {'__name__': 'rpe'}
exec(src, ns)
read_png = ns['read_png']

# colour steps, lowest first: (lower bound, hex); a cell shows the middle of its step
T2M = [(-99, '7f00ff'), (-8, '6c00ff'), (-6, '5700ff'), (-4, '4201ff'), (-2, '3220ff'), (0, '233cff'), (2, '0e62ff'), (4, '0376ff'),
       (6, '008bff'), (8, '00a8ff'), (10, '00c8ff'), (12, '00e4ff'), (14, '00fff3'), (16, '00ffbb'), (18, '00ff83'), (20, '00ff43'),
       (22, '00ff04'), (24, '4ef900'), (26, '79f600'), (28, 'b8f200'), (30, 'e9ef00'), (32, 'ffd800'), (34, 'ffba00'), (36, 'ff9800'),
       (38, 'ff7a00'), (40, 'ff5c00'), (42, 'ff4600'), (44, 'ff2c00'), (46, 'ff0500'), (48, 'e60000')]
T2V = [-9] + [b + 1 for b, _ in T2M[1:]]
WND = [(-99, '363E99'), (2, '2B54A8'), (6, '1F6BB7'), (8, '1383C6'), (10, '079AD5'), (12, '12ADD1'), (14, '37B6B7'), (16, '60C19A'),
       (18, '89CB7D'), (20, 'B1D561'), (22, 'D2DE4A'), (26, 'F4E731'), (30, 'FAC92C'), (34, 'F6A42C'), (40, 'F3812D'), (50, 'F16A2D'),
       (60, 'EF562D'), (70, 'ED422E'), (80, 'EA2F2F'), (90, 'EA205D'), (100, 'E82189'), (110, 'E523C0')]
WNV = [1] + [(WND[i][0] + (WND[i + 1][0] if i + 1 < len(WND) else WND[i][0] + 10)) / 2 for i in range(1, len(WND))]
TYPES = {'tx': ('t2m-max', T2M, T2V), 'tn': ('t2m-min', T2M, T2V), 'wx': ('ws-max', WND, WNV)}

LAT0, LON0, STEP = 29.05, 33.5, 0.025
M = lambda lat: math.degrees(math.log(math.tan(math.pi / 4 + math.radians(lat) / 2)))
px_x = lambda lon: 4 + (lon - 33.5) * 143
px_y = lambda lat: 4952.87 - 136.89 * M(lat)


def rgb(h): return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def grid(path, leg):
    w, h, d = read_png(path)
    L = [rgb(c) for _, c in leg]
    memo = {}

    def cls(x, y):
        o = (y * w + x) * 3; c = (d[o], d[o + 1], d[o + 2])
        if c not in memo:
            best = min(range(len(L)), key=lambda i: sum((a - b) ** 2 for a, b in zip(c, L[i])))
            memo[c] = best if sum((a - b) ** 2 for a, b in zip(c, L[best])) < 300 else -1
        return memo[c]
    ny = int(round((33.95 - LAT0) / STEP)) + 1; nx = int(round((36.5 - LON0) / STEP)) + 1
    rows = []
    for j in range(ny):
        lat = LAT0 + j * STEP; y = int(round(px_y(lat)))
        line = []
        for i in range(nx):
            x = int(round(px_x(LON0 + i * STEP)))
            if not (5 <= x < w - 5 and 5 <= y < h - 5): line.append('/'); continue
            k = cls(x, y)
            if k < 0:
                for r in (1, 2, 3):
                    cnt = collections.Counter(cls(x + dx, y + dy) for dy in range(-r, r + 1) for dx in range(-r, r + 1)
                                              if 0 <= x + dx < w and 0 <= y + dy < h)
                    cnt.pop(-1, None)
                    if cnt: k = cnt.most_common(1)[0][0]; break
            line.append('/' if k < 0 else chr(48 + k))
        rows.append(''.join(line))
    return ny, nx, ''.join(rows)


def rle(s):
    out, i = [], 0
    while i < len(s):
        j = i
        while j < len(s) and s[j] == s[i]: j += 1
        n = j - i
        out.append(s[i] + '~%d.' % n if n >= 4 else s[i] * n); i = j
    return ''.join(out)


def main():
    folder, lst = sys.argv[1], json.load(open(sys.argv[2]))['data']
    out = {'run': lst['run_time'][:13].replace(' ', ' ') + 'Z', 'lat0': LAT0, 'lon0': LON0, 'step': STEP, 'c': {}, 'v': {}}
    days = None
    for key, (code, leg, vals) in TYPES.items():
        maps = lst['maps'].get(code, {})
        ds = sorted(maps)
        ok = [t for t in ds if os.path.exists(os.path.join(folder, os.path.basename(maps[t])))]
        if days is None: days = ok
        days = [t for t in days if t in ok]
    for key, (code, leg, vals) in TYPES.items():
        maps = lst['maps'][code]; c = []
        for t in days:
            ny, nx, s = grid(os.path.join(folder, os.path.basename(maps[t])), leg); c.append(rle(s))
        out['c'][key] = c; out['v'][key] = vals; out['ny'], out['nx'] = ny, nx
        print('ai %s: %d days' % (key, len(c)), file=sys.stderr)
    out['t'] = days
    if not days: sys.exit('no complete days')
    json.dump(out, sys.stdout, separators=(',', ':'))


main()
