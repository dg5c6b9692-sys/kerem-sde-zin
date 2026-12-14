"""IMS 6-hour rain picture -> numbers, without a browser (for the Linux GitHub job, 2026-12-14).
Same rules as rain_picture_extract.js (keep the two in step): legend at y 147 (14 boxes, 40 px from x 121), white = 0,
nearest legend colour within distance 50 = step 1..14, otherwise a line: most common step within 1-3 px.
Panel slots from CFG; a slot is a panel when its frame lines are not white. 0.025 degree grid over 29.0-34.5 N, 33.0-36.0 E.
Valid time of panel n = run + 6n h, run = Last-Modified - 6 h rounded down to 6 h.
Usage: python3 -I rain_picture_extract.py CFG_JSON picture.png "Last-Modified header" > out.json
Standard library only. PNG: 8-bit, colour type 2 (RGB), 3 (palette) or 6 (RGBA), not interlaced."""
import sys, json, zlib, struct, math
from datetime import datetime, timezone, timedelta
from email.utils import parsedate_to_datetime
from zoneinfo import ZoneInfo


def read_png(path):
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('not a PNG')
    pos, idat, plte = 8, [], None
    while pos < len(data):
        n, typ = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if typ == b'IHDR':
            w, h, depth, ctype, _, _, inter = struct.unpack('>IIBBBBB', body)
        elif typ == b'PLTE':
            plte = body
        elif typ == b'IDAT':
            idat.append(body)
        pos += 12 + n
    if depth != 8 or inter != 0 or ctype not in (2, 3, 6):
        raise ValueError('unsupported PNG: depth %d type %d interlace %d' % (depth, ctype, inter))
    bpp = {2: 3, 3: 1, 6: 4}[ctype]
    raw = zlib.decompress(b''.join(idat))
    stride = w * bpp
    rows, prev, p = [], bytearray(stride), 0
    for _ in range(h):
        f = raw[p]; line = bytearray(raw[p + 1:p + 1 + stride]); p += 1 + stride
        if f == 1:
            for i in range(bpp, stride): line[i] = (line[i] + line[i - bpp]) & 255
        elif f == 2:
            for i in range(stride): line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride): line[i] = (line[i] + ((line[i - bpp] if i >= bpp else 0) + prev[i]) // 2) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0; b = prev[i]; c = prev[i - bpp] if i >= bpp else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line); prev = line
    # to one RGB bytearray
    rgb = bytearray(w * h * 3)
    for y, line in enumerate(rows):
        o = y * w * 3
        if ctype == 2:
            rgb[o:o + w * 3] = line
        elif ctype == 6:
            for x in range(w): rgb[o + 3 * x:o + 3 * x + 3] = line[4 * x:4 * x + 3]
        else:
            for x in range(w): k = line[x] * 3; rgb[o + 3 * x:o + 3 * x + 3] = plte[k:k + 3]
    return w, h, rgb


def main():
    cfg = json.loads(sys.argv[1]); pic = sys.argv[2]; lm = sys.argv[3]
    W, H, d = read_png(pic)
    if (W, H) != (800, 2300):
        raise SystemExit('size %dx%d' % (W, H))
    px = lambda x, y: d[(y * W + x) * 3:(y * W + x) * 3 + 3]
    LEG = [tuple(px(121 + b * 40 + 20, 147)) for b in range(14)]

    def cls(x, y):
        r, g, b = px(x, y)
        if r > 235 and g > 235 and b > 235: return 0
        best, bd = -1, 1e9
        for k, (pr, pg, pb) in enumerate(LEG):
            e = (pr - r) ** 2 + (pg - g) ** 2 + (pb - b) ** 2
            if e < bd: bd, best = e, k
        return best + 1 if bd < 2500 else -1

    def nw(x, y):
        r, g, b = px(x, y); return r < 235 or g < 235 or b < 235

    T, L, FW, FH = cfg['T'], cfg['L'], cfg['FW'], cfg['FH']
    panels = []
    for t in T:
        for l in L:
            n = 0
            for y in range(t, t + FH + 1): n += nw(l, y) + nw(l + FW, y)
            for x in range(l, l + FW + 1): n += nw(x, t) + nw(x, t + FH)
            if n > 800: panels.append((t, l))
    LAT0, LON0, DLAT, DLON, ST, NY, NX = 29.0, 33.0, 5.5, 3.0, 0.025, 220, 120
    rnd = lambda v: int(math.floor(v + 0.5))
    out = []
    for t, l in panels:
        s = []
        for j in range(NY):
            lat = LAT0 + (j + .5) * ST; y = rnd(t + .5 + (LAT0 + DLAT - lat) / DLAT * FH)
            for i in range(NX):
                lon = LON0 + (i + .5) * ST; x = rnd(l + .5 + (lon - LON0) / DLON * FW); k = cls(x, y)
                if k < 0:
                    for r in range(1, 4):
                        cnt = {}
                        for dy in range(-r, r + 1):
                            for dx in range(-r, r + 1):
                                xx, yy = x + dx, y + dy
                                if xx <= l or xx >= l + FW or yy <= t or yy >= t + FH: continue
                                q = cls(xx, yy)
                                if q >= 0: cnt[q] = cnt.get(q, 0) + 1
                        bk, bn = -1, 0
                        for key in sorted(cnt):
                            if cnt[key] > bn: bn, bk = cnt[key], key
                        k = bk
                        if k >= 0: break
                    if k < 0: k = 0
                s.append(chr(48 + k))
        out.append(''.join(s))
    lms = int(parsedate_to_datetime(lm).timestamp())
    run = (lms - 21600) // 21600 * 21600
    tz = ZoneInfo('Asia/Jerusalem')
    times = [datetime.fromtimestamp(run + (n + 1) * 21600, tz).strftime('%Y-%m-%d %H:%M:%S') for n in range(len(panels))]
    rs = datetime.fromtimestamp(run, timezone.utc).strftime('%Y-%m-%d %HZ')
    json.dump({'run': rs, 'lat0': LAT0 + ST / 2, 'lon0': LON0 + ST / 2, 'step': ST, 'ny': NY, 'nx': NX, 't': times, 'c': out},
              sys.stdout, separators=(',', ':'))
    print('%d panels, run %s' % (len(panels), rs), file=sys.stderr)


main()
