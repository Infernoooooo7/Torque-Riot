#!/usr/bin/env python3
"""Draws assets/textures/redline/bamboo.png: two sprays of bamboo leaves on transparent ground, side by
side. Original work; run with Pillow and numpy: python3 tools/redline/make_bamboo.py"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

CELL = 512  # px, one spray
SS = 3  # drawn that much larger, then shrunk
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "redline", "bamboo.png")


def blade(d, x, y, ang, length, width, col):
    """One leaf: a lance that sags towards its tip, lighter along the middle rib."""
    n = 12
    mid = []
    a = ang
    px, py = x, y
    for k in range(n + 1):
        mid.append((px, py, a))
        a += (math.pi / 2 - a) * 0.035  # hangs
        px += math.cos(a) * length / n
        py += math.sin(a) * length / n
    left, right = [], []
    for k, (mx, my, ma) in enumerate(mid):
        u = k / n
        w = width * (math.sin(math.pi * min(1.0, u ** 0.62)) ** 0.8) if 0 < u < 1 else 0.0
        left.append((mx - math.sin(ma) * w, my + math.cos(ma) * w))
        right.append((mx + math.sin(ma) * w, my - math.cos(ma) * w))
    d.polygon(left + right[::-1], fill=col + (255,))
    dark = tuple(int(c * 0.8) for c in col)
    d.polygon([(m[0], m[1]) for m in mid] + right[::-1], fill=dark + (255,))
    rib = tuple(min(255, int(c * 1.22)) for c in col)
    d.line([(m[0], m[1]) for m in mid], fill=rib + (255,), width=SS)


def spray(seed):
    r = random.Random(seed)
    size = CELL * SS
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    twigs = []
    for t in range(7):  # twigs fan out from the middle of the left edge
        a = math.radians(-46 + t * 15 + r.uniform(-6, 6))
        x, y = size * 0.02, size * 0.44
        pts = [(x, y)]
        length = size * r.uniform(0.6, 0.84)
        for _ in range(14):
            a += (math.radians(38) - a) * 0.04 + r.uniform(-0.05, 0.05)
            x += math.cos(a) * length / 14
            y += math.sin(a) * length / 14
            pts.append((x, y))
        twigs.append(pts)
        d.line(pts, fill=(92, 104, 44, 255), width=int(SS * 2.4))
    leaves = []
    for pts in twigs:
        for k in range(2, len(pts)):
            for _ in range(4):
                leaves.append((r.random(), pts[k], math.atan2(pts[k][1] - pts[k - 1][1], pts[k][0] - pts[k - 1][0])))
    leaves.sort(key=lambda q: q[0])
    for depth, (x, y), a in leaves:  # the ones behind first, and darker
        light = 0.5 + 0.5 * depth
        base = (r.randint(96, 134), r.randint(140, 172), r.randint(46, 68))
        if r.random() < 0.06:
            base = (178, 160, 84)  # a dry one
        col = tuple(int(c * light) for c in base)
        ang = a + r.choice((-1, 1)) * r.uniform(0.25, 0.95)
        length = size * r.uniform(0.13, 0.23)
        end = x + math.cos(ang) * length
        if end > size * 0.985 or y + length > size * 0.99 or y - length * 0.6 < 0:
            continue
        blade(d, x, y, ang, length, size * r.uniform(0.0085, 0.013), col)
    return im.resize((CELL, CELL), Image.LANCZOS)


def bleed(im):
    """Leaf colour under the transparent pixels, so small mipmaps keep no dark fringe."""
    out = im.copy()
    for radius in (2, 6, 18, 60):
        soft = im.filter(ImageFilter.GaussianBlur(radius))
        px, sp = out.load(), soft.load()
        for y in range(im.height):
            for x in range(im.width):
                if px[x, y][3] < 8 and px[x, y][:3] == (0, 0, 0) and sp[x, y][3] > 0:
                    c = sp[x, y]
                    px[x, y] = (c[0], c[1], c[2], 0)
    return out


def main():
    sheet = Image.new("RGBA", (CELL * 2, CELL), (0, 0, 0, 0))
    for k in range(2):
        sheet.paste(spray(11 + k), (CELL * k, 0))
    bleed(sheet).save(OUT, optimize=True)


if __name__ == "__main__":
    main()
