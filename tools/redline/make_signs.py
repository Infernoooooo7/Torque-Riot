#!/usr/bin/env python3
"""Paint the neon sign and billboard atlas of REDLINE (our own made-up brands, original artwork).
Left half: 8 wide boards (2 x 4, 512 x 256 each). Right half: 16 tall signs (8 x 2, 128 x 512 each).
Usage: python3 tools/redline/make_signs.py  -> assets/textures/redline/signs.jpg  (needs Pillow, numpy)"""
import math
import pathlib
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
STENCIL = ROOT / "assets/fonts/sairastencilone/SairaStencilOne-Regular.ttf"
SEMI = ROOT / "assets/fonts/barlowsemicondensed/BarlowSemiCondensed-SemiBold.ttf"
random.seed(5)


def font(f, s):
    return ImageFont.truetype(str(f), s)


def gradient(w, h, a, b, angle=0.0):
    y, x = np.mgrid[0:h, 0:w]
    t = np.clip(((x / w - .5) * math.sin(angle) + (y / h - .5) * math.cos(angle)) + .5, 0, 1)[..., None]
    return Image.fromarray((np.array(a) * (1 - t) + np.array(b) * t).astype("uint8"))


def glow(im, draw_fn, blur=8, gain=1.6):
    layer = Image.new("RGB", im.size)
    draw_fn(ImageDraw.Draw(layer))
    soft = np.asarray(layer.filter(ImageFilter.GaussianBlur(blur)), float) * gain
    out = np.clip(np.asarray(im, float) + soft + np.asarray(layer, float), 0, 255)
    return Image.fromarray(out.astype("uint8"))


def fit(d, text, f, w, h):
    s = h
    while s > 8:
        ft = font(f, s)
        b = d.textbbox((0, 0), text, font=ft)
        if b[2] - b[0] <= w and b[3] - b[1] <= h:
            return ft
        s -= 2
    return font(f, 8)


def centred(d, box, text, f, fill):
    ft = fit(d, text, f, box[2] - box[0], box[3] - box[1])
    b = d.textbbox((0, 0), text, font=ft)
    d.text(((box[0] + box[2] - b[0] - b[2]) / 2, (box[1] + box[3] - b[1] - b[3]) / 2), text, font=ft, fill=fill)


def wide(k):
    W, H = 512, 256
    if k == 0:  # an energy drink
        im = gradient(W, H, (8, 10, 40), (190, 10, 90), 1.0)
        im = glow(im, lambda d: d.polygon([(70, 20), (150, 20), (112, 108), (168, 108), (60, 240), (92, 138), (44, 138)], fill=(255, 220, 40)), 14)
        d = ImageDraw.Draw(im)
        centred(d, (180, 50, 490, 150), "OKTAVOLT", STENCIL, (255, 255, 255))
        centred(d, (190, 160, 480, 205), "DRINK THE THUNDER", SEMI, (255, 220, 60))
    elif k == 1:  # an airline of the bay
        im = gradient(W, H, (255, 130, 50), (60, 20, 110), 0.2)
        im = glow(im, lambda d: d.ellipse((300, 60, 460, 220), fill=(255, 190, 90)), 24, 1.0)
        d = ImageDraw.Draw(im)
        for i in range(7):
            d.rectangle((290, 150 + i * 12, 470, 153 + i * 13), fill=(110, 35, 105))
        d.polygon([(40, 190), (250, 120), (262, 130), (160, 180), (120, 230), (100, 230), (110, 196), (50, 206)], fill=(255, 255, 255))
        centred(d, (30, 24, 330, 96), "SKYLARQ AIR", SEMI, (255, 255, 255))
    elif k == 2:  # phones
        im = gradient(W, H, (4, 26, 46), (0, 150, 170), 1.4)
        def rings(d):
            for r in range(20, 120, 16):
                d.arc((390 - r, 128 - r, 390 + r, 128 + r), 20 + r, 250 + r, fill=(60, 255, 230), width=5)
        im = glow(im, rings, 10)
        d = ImageDraw.Draw(im)
        centred(d, (24, 60, 270, 150), "ZENBYTE", STENCIL, (235, 255, 255))
        centred(d, (24, 160, 270, 196), "THINK IN LIGHT", SEMI, (90, 255, 230))
    elif k == 3:  # noodles
        im = gradient(W, H, (6, 40, 52), (10, 96, 92), 0.6)
        d = ImageDraw.Draw(im)
        for i in range(7):  # strands lifted straight out of the bowl by the chopsticks
            x = 96 + i * 11
            d.line([(x + 3 * math.sin(y * .16 + i), y) for y in range(44, 140, 4)], fill=(250, 236, 190), width=5)
        d.line((58, 62, 232, 34), fill=(190, 60, 40), width=8)
        d.line((58, 48, 232, 24), fill=(190, 60, 40), width=8)
        d.pieslice((40, 40, 230, 230), 0, 180, fill=(235, 90, 60))
        d.rectangle((34, 126, 236, 140), fill=(250, 240, 220))
        d.rectangle((104, 226, 166, 238), fill=(250, 240, 220))
        centred(d, (250, 40, 495, 140), "MOGURA", STENCIL, (255, 245, 220))
        centred(d, (250, 150, 495, 200), "NOODLES ALL NIGHT", SEMI, (255, 215, 90))
    elif k == 4:  # tyres
        im = gradient(W, H, (240, 190, 0), (255, 120, 0), 1.2)
        d = ImageDraw.Draw(im)
        d.ellipse((300, 10, 536, 246), fill=(16, 16, 18))
        d.ellipse((350, 60, 486, 196), fill=(200, 200, 205))
        for a in range(0, 360, 45):
            x, y = 418 + 58 * math.cos(math.radians(a)), 128 + 58 * math.sin(math.radians(a))
            d.line((418, 128, x, y), fill=(60, 60, 66), width=12)
        centred(d, (20, 46, 300, 140), "GRIPWELL", STENCIL, (12, 12, 14))
        centred(d, (20, 150, 300, 196), "STICKS TO THE STORY", SEMI, (12, 12, 14))
    elif k == 5:  # a synth duo
        im = gradient(W, H, (20, 0, 50), (90, 0, 140), 0.1)
        def bars(d):
            for i in range(32):
                h = 30 + 90 * abs(math.sin(i * .55) * math.cos(i * .21))
                d.rectangle((14 + i * 15.4, 236 - h, 24 + i * 15.4, 236), fill=(int(255 - i * 6), 40, int(120 + i * 4)))
        im = glow(im, bars, 7)
        d = ImageDraw.Draw(im)
        centred(d, (30, 20, 482, 110), "VIOLET HOUR", STENCIL, (255, 255, 255))
    elif k == 6:  # insurance, dry humour
        im = gradient(W, H, (235, 240, 245), (160, 205, 235), 0.4)
        d = ImageDraw.Draw(im)
        d.polygon([(60, 60), (130, 36), (200, 60), (200, 140), (130, 220), (60, 140)], fill=(20, 80, 170))
        d.line((92, 124, 122, 156, 172, 92), fill=(255, 255, 255), width=16)
        centred(d, (220, 50, 494, 120), "FENWICK MUTUAL", SEMI, (12, 40, 90))
        centred(d, (220, 132, 494, 170), "WE SAW THAT CORNER", SEMI, (30, 90, 160))
    else:  # the series itself
        im = gradient(W, H, (10, 10, 12), (60, 0, 6), 1.3)
        def slashes(d):
            for i in range(6):
                d.polygon([(330 + i * 34, 20), (350 + i * 34, 20), (270 + i * 34, 236), (250 + i * 34, 236)], fill=(255, 20, 30))
        im = glow(im, slashes, 10, 1.2)
        d = ImageDraw.Draw(im)
        d.rectangle((0, 84, 512, 172), fill=(8, 8, 10))
        centred(d, (20, 92, 492, 164), "REDLINE SERIES", STENCIL, (255, 255, 255))
    return im


TALL = [("HOTEL ORBIT", (255, 40, 140)), ("KARAOKE", (40, 220, 255)), ("MOGURA", (255, 70, 30)), ("ARCADE", (150, 80, 255)),
        ("OPEN 24H", (60, 255, 140)), ("BAR LUMEN", (255, 170, 40)), ("ZENBYTE", (60, 255, 230)), ("PAWN + GO", (255, 230, 60)),
        ("CLUB TIDE", (60, 120, 255)), ("TATTOO", (255, 50, 60)), ("RAMEN", (255, 130, 40)), ("VINYL", (255, 60, 220)),
        ("DOCK 9", (90, 200, 255)), ("CASINO", (255, 200, 60)), ("SYNTH", (190, 60, 255)), ("GARAGE", (120, 255, 90))]


def tall(k):
    text, c = TALL[k]
    im = gradient(128, 512, tuple(v // 14 + 5 for v in c), tuple(v // 6 for v in c))
    white = k % 3 == 0

    def body(d):
        d.rounded_rectangle((8, 8, 119, 503), 12, outline=c, width=6)
        letters = text.replace(" ", "\0")
        step = 470 / len(letters)
        for i, ch in enumerate(letters):
            if ch != "\0":
                centred(d, (26, 24 + i * step + 3, 102, 24 + (i + 1) * step - 5), ch, STENCIL if k % 2 else SEMI, (255, 255, 255) if white else c)
    return glow(im, body, 7, 1.3)


atlas = Image.new("RGB", (2048, 1024))
for k in range(8):
    atlas.paste(wide(k), ((k % 2) * 512, (k // 2) * 256))
for k in range(16):
    atlas.paste(tall(k), (1024 + (k % 8) * 128, (k // 8) * 512))
out = ROOT / "assets/textures/redline"
out.mkdir(parents=True, exist_ok=True)
atlas.save(out / "signs.jpg", quality=90)
