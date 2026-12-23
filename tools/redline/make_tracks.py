#!/usr/bin/env python3
"""Draw the REDLINE circuits: corners as (x, z, radius) in metres, joined by straights, eased into
flowing curves, with heights, widths and set pieces placed by corner number (2.5 = halfway from
corner 2 to corner 3). Writes data/redline/tracks/<id>.tres and, with --plot DIR, a plan PNG.

Usage: python3 tools/redline/make_tracks.py [--plot DIR] [--only id]   (needs numpy; Pillow for plots)"""
import argparse
import math
import pathlib

import numpy as np

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
STEP = 1.0  # m between working points
POINT_EVERY = 24.0  # m between control points in the .tres
EASE = 16.0  # m: gaussian that turns corner arcs into easements
HEIGHT_EASE = 30.0  # m: the same for the height profile
BANK_DEG_PER_CURVE = 900.0  # deg of bank per 1/m of curvature: R 100 m -> 9 deg
BANK_MAX = 11.0

TRACKS = {
    "neon_bay": {
        "name": "Neon Bay", "order": 0, "env": "neon_bay", "laps": 2,
        "blurb": "Wet neon canyons, a harbour bridge and a tunnel that never sleeps",
        "corners": [(-330, 236, 92), (300, 236, 140), (286, -58, 125), (62, -72, 95), (54, 446, 165),
                    (-420, 476, 210), (-560, 330, 200), (-545, -190, 210), (-330, -372, 170), (-120, -330, 125), (-150, -60, 300)],
        "start": 0.42, "scale": 1.0,
        "heights": [(0, 0), (1, 0), (1.55, 5), (2, 9), (3, 13), (3.5, 14), (4.2, 12), (5, 8), (6, 12), (6.5, 25), (7, 17), (8, 7),
                    (9, 1), (9.5, 0.3), (10, 0.3), (10.6, 0)],
        "widths": [(0, 20), (0.5, 22), (1, 20), (2, 18), (4, 18), (5, 20), (6.5, 20), (8, 18), (9.5, 17), (10.5, 19)],
        "pieces": [("deck", 1.75, 5.2, {}), ("bridge", 6.12, 6.93, {}), ("tunnel", 8.75, 10.62, {"style": "strobe"}),
                   ("canyon", 0.12, 1.4, {}), ("waterfront", 5.2, 6.05, {})],
    },
    "costa_alta": {
        "name": "Costa Alta", "order": 1, "env": "costa_alta", "laps": 2,
        "blurb": "Golden hour above the sea: cliffs, white villages and one big jump",
        "corners": [(330, 262, 180), (60, 300, 330), (-250, 236, 230), (-470, 150, 150), (-560, -90, 210), (-470, -330, 125),
                    (-215, -300, 80), (-140, -470, 85), (150, -450, 150), (255, -235, 100), (430, -190, 110), (535, 60, 190)],
        "start": 1.4, "scale": 1.0,
        "heights": [(0, 24), (1, 17), (2, 16), (3, 20), (4, 24), (5, 34), (6, 46), (7, 56), (8, 62), (8.5, 60), (9, 52), (10, 42), (11, 32)],
        "widths": [(0, 17), (1.5, 19), (3, 17), (4, 17), (5, 16), (6, 15.5), (8, 16), (9, 16), (11, 17)],
        "pieces": [("tunnel", 3.45, 4.75, {"style": "windows", "open_side": -1}), ("viaduct", 10.35, 11.45, {}),
                   ("town", 6.6, 9.1, {}), ("jump", 0.52, 0.52, {})],
        "bumps": [(0.52, 3.2, 46.0, 27.0)],
    },
    "glacier_pass": {
        "name": "Glacier Pass", "order": 2, "env": "glacier_pass", "laps": 2,
        "blurb": "Over the dam, up the hairpins and flat out down through the pines",
        "corners": [(300, 330, 220), (-60, 372, 420), (-370, 300, 175), (-440, 60, 170), (-240, -30, 40), (-450, -180, 42),
                    (-250, -335, 140), (0, -250, 240), (210, -390, 165), (440, -290, 150), (405, -40, 230), (520, 150, 170)],
        "bank_max": 7.5,
        "start": 1.2, "scale": 1.0,
        "heights": [(0, 20), (1, 20), (2, 24), (3, 36), (4, 50), (5, 66), (6, 82), (7, 86), (8, 76), (9, 60), (10, 42), (11, 27)],
        "widths": [(0, 18), (1, 18), (3, 17), (4, 18), (5, 18), (6, 16), (9, 17), (11, 18)],
        "pieces": [("dam", 0.45, 1.62, {}), ("gallery", 6.15, 7.35, {"open_side": -1}), ("gallery", 9.5, 10.1, {"open_side": -1}),
                   ("forest", 2.2, 5.6, {}), ("bridge_arch", 7.5, 8.05, {})],
    },
    "red_mesa": {
        "name": "Red Mesa", "order": 3, "env": "red_mesa", "laps": 2,
        "blurb": "Red rock, a slot canyon and a steel arch right over the top of it",
        "corners": [(-480, 336, 108), (-60, 372, 520), (330, 336, 130), (400, 120, 110), (-300, -130, 150), (-390, -370, 120),
                    (-90, -430, 260), (210, -370, 200), (450, -390, 115), (440, -160, 112), (-430, 66, 125)],
        "start": 0.5, "scale": 0.95,
        "heights": [(0, 22), (1, 20), (2, 21), (3, 25), (3.5, 27), (4, 34), (5, 48), (6, 58), (7, 63), (8, 64), (9, 60), (9.5, 53), (10, 34)],
        "widths": [(0, 19), (1, 20), (2, 18), (3, 17), (3.5, 16), (4, 17), (6, 18), (8, 17), (9.5, 17), (10, 18)],
        "pieces": [("slot", 3.2, 3.86, {}), ("bridge_arch", 9.36, 9.63, {}), ("town", 0.3, 1.6, {}), ("rim", 4.9, 8.2, {}), ("jump", 6.5, 6.5, {})],
        "bumps": [(6.5, 3.0, 48.0, 28.0)],
    },
    "sakura_heights": {
        "name": "Sakura Heights", "order": 4, "env": "sakura_heights", "laps": 2,
        "blurb": "Blossom, temple gates and mountain bends above the morning mist",
        "corners": [(-360, 360, 200), (0, 310, 360), (330, 372, 150), (500, 170, 120), (250, 30, 52), (480, -110, 60), (420, -360, 150),
                    (130, -290, 180), (-90, -450, 130), (-390, -400, 150), (-320, -130, 120), (-540, 90, 170)],
        "bank_max": 8.0,
        "start": 0.5, "scale": 1.0,
        "heights": [(0, 18), (1, 18), (2, 20), (3, 32), (4, 46), (5, 62), (6, 78), (7, 84), (8, 76), (9, 62), (10, 46), (11, 28)],
        "widths": [(0, 18), (1, 18), (3, 17), (4, 18), (5, 18), (6, 16), (9, 16), (11, 17)],
        "pieces": [("gates", 1.72, 2.75, {}), ("bamboo", 7.6, 8.8, {}), ("viaduct", 9.3, 9.85, {}), ("temple", 0.1, 1.5, {}), ("gallery", 6.2, 6.75, {"open_side": -1})],
    },
    "crown_city": {
        "name": "Crown City", "order": 5, "env": "crown_city", "laps": 2,
        "blurb": "A glass capital at noon: grand boulevards, a sky road and two bridges",
        "corners": [(-560, 330, 125), (-60, 352, 700), (440, 320, 135), (460, 40, 120), (130, 30, 125), (110, -390, 130), (-300, -410, 125),
                    (-310, -110, 120), (-600, -90, 130)],
        "start": 0.45, "scale": 1.0,
        "heights": [(0, 0), (1, 0), (2, 0), (3, 1), (4, 5), (4.5, 15), (5, 17), (5.6, 16), (6, 15), (6.5, 11), (7, 1.5), (7.5, 0), (8, 0)],
        "widths": [(0, 20), (0.5, 22), (1.5, 22), (2, 19), (3, 19), (4, 18), (4.5, 20), (6, 18), (7, 19), (8, 19)],
        "pieces": [("canyon", 0.2, 3.9, {}), ("bridge", 4.24, 4.74, {}), ("deck", 4.75, 6.2, {}), ("low_bridge", 6.28, 6.72, {}), ("park", 6.9, 7.9, {}),
                   ("tunnel", 8.22, 8.74, {"style": "day"})],
    },
}


def fillet(corners):
    """Closed polyline of straights and corner arcs; returns points and the arc-length of each corner."""
    n = len(corners)
    pts, marks = [], []
    for i in range(n):
        p0, p1, p2 = (np.array(corners[(i + o) % n][:2], float) for o in (-1, 0, 1))
        r = corners[i][2]
        a, b = (p0 - p1), (p2 - p1)
        a /= np.linalg.norm(a)
        b /= np.linalg.norm(b)
        ang = math.acos(np.clip(a @ b, -1, 1))
        cut = r / math.tan(ang / 2)
        room = min(np.linalg.norm(p0 - p1), np.linalg.norm(p2 - p1))
        if cut > room * 0.62:
            print(f"  corner {i}: radius {r} needs {cut:.0f} m of {room:.0f} m straight")
        c = p1 + (a + b) / np.linalg.norm(a + b) * (r / math.sin(ang / 2))
        s, e = p1 + a * cut - c, p1 + b * cut - c
        a0 = math.atan2(s[1], s[0])
        d = (math.atan2(e[1], e[0]) - a0 + math.pi) % (2 * math.pi) - math.pi
        k = max(6, int(abs(d) * r / 4))
        for j in range(k + 1):
            t = a0 + d * j / k
            pts.append(c + r * np.array([math.cos(t), math.sin(t)]))
            if j == k // 2:
                marks.append(len(pts) - 1)
    return np.array(pts), marks


def smooth(v, sigma, step):
    """Periodic gaussian along axis 0."""
    n = len(v)
    k = np.fft.fftfreq(n, d=step)
    g = np.exp(-2 * (math.pi * k * sigma) ** 2)
    if v.ndim == 1:
        return np.fft.ifft(np.fft.fft(v) * g).real
    return np.stack([smooth(v[:, c], sigma, step) for c in range(v.shape[1])], axis=1)


def resample(p, step):
    q = np.vstack([p, p[:1]])
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    n = int(round(d[-1] / step))
    s = np.arange(n) * d[-1] / n
    return np.stack([np.interp(s, d, q[:, c]) for c in range(p.shape[1])], axis=1), d


def build(tid, t):
    pts, marks = fillet([(x * t["scale"], z * t["scale"], r) for x, z, r in t["corners"]])
    xz, d = resample(pts, STEP)
    total = d[-1]
    n = len(xz)
    us = list(range(len(marks))) + [len(marks)]
    ms = [d[m] for m in marks]
    ms.append(ms[0] + total)

    def at(u):  # corner number -> metres on the working line (before the start line is moved)
        u = u % len(marks)
        return np.interp(u, us, ms) % total

    def profile(keys):
        ks = sorted((at(u), v) for u, v in keys)
        xs = [ks[-1][0] - total] + [k[0] for k in ks] + [ks[0][0] + total]
        vs = [ks[-1][1]] + [k[1] for k in ks] + [ks[0][1]]
        return np.interp(np.arange(n) * total / n, xs, vs)

    y = smooth(profile(t["heights"]), HEIGHT_EASE, STEP)
    for u, h, up, down in t.get("bumps", []):  # a jump: long run up, short drop away
        s = np.arange(n) * total / n
        o = (s - at(u) + total / 2) % total - total / 2
        y += h * np.where(o < 0, np.exp(-(o / up) ** 2), np.exp(-(o / down) ** 2))
    xz = smooth(xz, EASE, STEP)
    mid = (xz.min(axis=0) + xz.max(axis=0)) / 2  # the minimap is centred on the origin
    xz = xz - mid
    w = smooth(profile(t["widths"]), 25, STEP)
    p = np.stack([xz[:, 0], y, xz[:, 1]], axis=1)
    i0 = int(at(t["start"]) / total * n)
    p, w = np.roll(p, -i0, axis=0), np.roll(w, -i0)
    p3, d3 = resample(np.column_stack([p, w]), STEP)
    length = float(np.sum(np.linalg.norm(np.diff(np.vstack([p3[:, :3], p3[:1, :3]]), axis=0), axis=1)))
    p, w = p3[:, :3], p3[:, 3]
    n = len(p)
    step = length / n
    head = np.unwrap(np.arctan2(np.roll(p[:, 0], -2) - np.roll(p[:, 0], 2), -(np.roll(p[:, 2], -2) - np.roll(p[:, 2], 2))))
    turn = round((head[-1] - head[0]) / (2 * math.pi)) * 2 * math.pi
    lin = head - turn * np.arange(n) / n
    curve = (np.roll(lin, -2) - np.roll(lin, 2))
    curve = (curve + math.pi) % (2 * math.pi) - math.pi
    curve = curve / (4 * step) + turn / n / step
    bank = smooth(np.clip(curve * BANK_DEG_PER_CURVE, -t.get("bank_max", BANK_MAX), t.get("bank_max", BANK_MAX)), 20, step)
    p[:, 1] += np.abs(np.sin(np.radians(bank))) * (w / 2 + 1.6)  # bends tilt about their low edge, which stays on the ground
    slope = (np.roll(p[:, 1], -2) - np.roll(p[:, 1], 2)) / (4 * step)
    vert = (np.roll(slope, -4) - np.roll(slope, 4)) / (8 * step)

    def metres(u):
        return ((at(u) - at(t["start"])) % total) / total * length

    pieces = [dict(kind=k, **{"from": round(metres(a), 1), "to": round(metres(b), 1)}, **extra) for k, a, b, extra in t["pieces"]]
    print(f"{tid}: {length:.0f} m, min radius {1 / np.abs(curve).max():.0f} m, slope {slope.max() * 100:.1f}/{slope.min() * 100:.1f} %, "
          f"height {p[:, 1].min():.1f}..{p[:, 1].max():.1f}, crest radius {1 / -vert.min():.0f} m, dip radius {1 / vert.max():.0f} m")
    # closest approach of different parts of the road (flat distance), and the height between them there
    sub = p[::4]
    for i in range(len(sub)):
        gap = np.abs((np.arange(len(sub)) - i + len(sub) // 2) % len(sub) - len(sub) // 2) * 4
        dist = np.hypot(sub[:, 0] - sub[i, 0], sub[:, 2] - sub[i, 2])
        dist[gap < 160] = 1e9
        j = int(dist.argmin())
        if dist[j] < 42 and i < j and i % 4 == 0:
            print(f"  near itself: s={i * 4} and s={j * 4}: {dist[j]:.0f} m apart, {abs(sub[i, 1] - sub[j, 1]):.1f} m in height")
    for q in pieces:
        print("  ", q)
    return p, w, bank, pieces, length, mid


def fmt(v):
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def variant(v):
    if isinstance(v, str):
        return f'&"{v}"'
    return repr(float(v)) if isinstance(v, float) else repr(v)


def write(tid, t, p, w, bank, pieces, mid):
    n = len(p)
    m = int(round(n / POINT_EVERY))
    idx = [int(round(i * n / m)) % n for i in range(m)]
    half = np.abs(p[:, [0, 2]]).max() + 60.0  # minimap extent about the origin
    tile = 32.0
    body = f'''[gd_resource type="Resource" script_class="RedlineTrackDef" load_steps=2 format=3]

[ext_resource type="Script" path="res://src/redline/redline_track_def.gd" id="1"]

[resource]
script = ExtResource("1")
id = &"{tid}"
display_name = "{t["name"]}"
blurb = "{t["blurb"]}"
environment = &"{t["env"]}"
order = {t["order"]}
laps = {t["laps"]}
points3 = PackedVector3Array({", ".join(fmt(c) for i in idx for c in p[i])})
widths = PackedFloat32Array({", ".join(fmt(w[i]) for i in idx)})
banks = PackedFloat32Array({", ".join(fmt(bank[i]) for i in idx)})
set_pieces = Array[Dictionary]([{", ".join("{" + ", ".join(f'"{k}": {variant(v)}' for k, v in q.items()) + "}" for q in pieces)}])
plan_origin = Vector2({fmt(mid[0])}, {fmt(mid[1])})
road_width = {fmt(float(np.mean(w)))}
runoff = 1.6
checkpoint_every = 40.0
key_checkpoints = 8
kerb_radius = 190.0
kerb_width = 1.1
grid_rows_gap = 9.0
grid_lane_offset = 4.0
floor_tiles = {int(math.ceil(half * 2 / tile))}
floor_tile_size = {tile}
'''
    (ROOT / "data/redline/tracks" / f"{tid}.tres").write_text(body)


def plot(tid, p, w, pieces, length, out):
    from PIL import Image, ImageDraw
    lo, hi = p.min(axis=0), p.max(axis=0)
    s = 900 / max(hi[0] - lo[0], hi[2] - lo[2])
    im = Image.new("RGB", (1000, 1000 + 200), "white")
    d = ImageDraw.Draw(im)
    q = [((x - lo[0]) * s + 50, (z - lo[2]) * s + 50) for x, _, z in p]
    d.line(q + q[:1], fill="black", width=max(2, int(18 * s)))
    n = len(p)
    cols = ["red", "blue", "green", "orange", "purple", "brown"]
    for k, e in enumerate(pieces):
        a, b = int(e["from"] / length * n), int(e["to"] / length * n)
        seg = [q[i % n] for i in range(a, b + 1 if b >= a else b + n + 1)]
        if len(seg) > 1:
            d.line(seg, fill=cols[k % 6], width=5)
        d.text(seg[len(seg) // 2], e["kind"], fill=cols[k % 6])
    for m in range(0, int(length), 100):
        i = int(m / length * n)
        d.text(q[i], str(m), fill="black")
    ys = [(50 + 900 * i / n, 1170 - (p[i, 1] - lo[1]) * 2) for i in range(n)]
    d.line(ys, fill="blue", width=2)
    im.save(pathlib.Path(out) / f"{tid}.png")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--plot")
    ap.add_argument("--only")
    a = ap.parse_args()
    for tid, t in TRACKS.items():
        if a.only and tid != a.only:
            continue
        p, w, bank, pieces, length, mid = build(tid, t)
        write(tid, t, p, w, bank, pieces, mid)
        if a.plot:
            plot(tid, p, w, pieces, length, a.plot)
