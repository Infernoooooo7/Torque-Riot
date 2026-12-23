#!/usr/bin/env python3
"""Draws the cherry tree of Sakura Heights (assets/textures/redline/cherry.png): our own picture, made
of branches and some twenty thousand petals. Usage: python3 tools/redline/make_cherry.py"""
import math
import random

from PIL import Image, ImageDraw

SIZE, SS = 512, 2
N = SIZE * SS
rnd = random.Random(12)
img = Image.new("RGBA", (N, N), (236, 200, 208, 0))
d = ImageDraw.Draw(img)
tips = []


def branch(x, y, ang, length, width, depth):
    steps = 26
    for _ in range(steps):
        nx, ny = x + math.cos(ang) * length / steps, y - math.sin(ang) * length / steps
        for off, wide, shade in ((0.0, 1.0, (40, 28, 27)), (-0.16, 0.6, (66, 47, 43)), (-0.26, 0.24, (98, 74, 66))):
            r = width * wide / 2
            d.ellipse((nx + off * width - r, ny - r, nx + off * width + r, ny + r), fill=shade + (255,))
        x, y = nx, ny
        ang += rnd.uniform(-0.06, 0.06)
        width *= 0.99
    if depth == 0:
        tips.append((x, y))
        return
    if depth <= 2:
        tips.append((x, y))
    for k in range(3 if depth > 2 else 2):
        side = (-1, 1, 0)[k]
        branch(x, y, ang + side * rnd.uniform(0.35, 0.62) + rnd.uniform(-0.1, 0.1), length * rnd.uniform(0.64, 0.8), width * 0.68, depth - 1)


branch(N * 0.53, N * 0.99, math.pi / 2 + 0.06, N * 0.215, N * 0.055, 4)
# Clouds of blossom round the twigs: dark first, light last and towards the top left.
clumps = []
for x, y in tips:
    for _ in range(2):
        clumps.append((x + rnd.gauss(0, N * 0.03), y + rnd.gauss(0, N * 0.022), rnd.uniform(0.045, 0.085) * N))
clumps = [(min(max(x, r * 1.25), N - r * 1.25), min(max(y, r * 1.2), N * 0.72), r) for x, y, r in clumps]
clumps.sort(key=lambda c: -c[1])  # lower ones first: each cloud shades the one under it
for x, y, r in clumps:
    if rnd.random() < 0.12:
        continue
    for layer in range(3):
        for _ in range((130, 120, 80)[layer]):
            a, q = rnd.uniform(0, math.tau), math.sqrt(rnd.random()) * r * (1.25, 1.02, 0.72)[layer]
            px = x + math.cos(a) * q - (0, 0.1, 0.24)[layer] * r
            py = y + math.sin(a) * q * 0.72 - (-0.2, 0.06, 0.28)[layer] * r
            v = (0.62, 0.82, 1.0)[layer] + rnd.uniform(-0.09, 0.09)
            c = (int(min(255, 255 * v)), int(min(255, (205, 224, 240)[layer] * v)), int(min(255, (222, 234, 244)[layer] * v)), 255)
            s = rnd.uniform(0.002, 0.0046) * N
            d.ellipse((px - s, py - s * 0.8, px + s, py + s * 0.8), fill=c)
box = img.getchannel("A").getbbox()
side = max(box[2] - box[0], box[3] - box[1])
mid = (box[0] + box[2]) // 2
img = img.crop((mid - side // 2, box[3] - side, mid - side // 2 + side, box[3]))
out = img.resize((SIZE, SIZE), Image.LANCZOS)
# clear pixels take the blossom's colour, so far mipmaps do not turn dark
out.save("assets/textures/redline/cherry.png", optimize=True)
print("cherry.png", out.getbbox())
