#!/usr/bin/env python3
"""Build the Android adaptive app icon from the rendered foreground (tools/icon/render_icon.gd).

Usage: python3 tools/icon/compose_icon.py <fg_render.png> <car_only_render.png> <out_dir>
Writes icon_foreground_432.png, icon_background_432.png, icon_monochrome_432.png, icon_192.png,
icon_preview_512.png (circle-masked, as a launcher shows it).
Adaptive icons: 108 dp layers, the launcher shows the middle 72 dp and guarantees only a 66 dp circle,
so the car is fitted inside ~68% of the layer.
"""
import math
import sys
from PIL import Image, ImageDraw, ImageFilter

N = 432
FIT = 0.6  # car + sparks inside the 66 dp safe circle (0.61 of the layer)
OUTLINE = (255, 214, 64)  # bold rim around the car: reads at 48 px
BG_IN = (46, 128, 255)   # electric blue core
BG_OUT = (8, 16, 58)     # deep navy rim
STREAK = (120, 190, 255)


def background() -> Image.Image:
    img = Image.new("RGB", (N, N))
    px = img.load()
    cx, cy = N * 0.5, N * 0.46
    for y in range(N):
        for x in range(N):
            d = min(1.0, math.hypot(x - cx, y - cy) / (N * 0.62))
            t = d ** 1.3
            px[x, y] = tuple(int(BG_IN[i] * (1 - t) + BG_OUT[i] * t) for i in range(3))
    # Diagonal speed streaks: motion behind the sliding car.
    streaks = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(streaks)
    for k, (off, w, a) in enumerate([(-150, 10, 70), (-95, 5, 55), (-40, 14, 45), (30, 6, 60), (95, 9, 40), (150, 5, 50)]):
        x0 = N * 0.5 + off
        d.line([(x0 - 260, N + 40), (x0 + 260, -40)], fill=STREAK + (a,), width=w)
    streaks = streaks.filter(ImageFilter.GaussianBlur(2))
    img = img.convert("RGBA")
    img.alpha_composite(streaks)
    return img


def foreground(render: Image.Image, car_only: Image.Image) -> Image.Image:
    box = render.getbbox()
    car = render.crop(box)
    body = car_only.crop(box)
    s = FIT * N / max(car.size)
    size = (max(1, int(car.width * s)), max(1, int(car.height * s)))
    car = car.resize(size, Image.LANCZOS)
    body = body.resize(size, Image.LANCZOS)
    out = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    # A soft dark shadow under the car keeps it readable on any wallpaper-tinted launcher.
    shadow = Image.new("RGBA", car.size, (0, 0, 0, 0))
    shadow.putalpha(car.getchannel("A").point(lambda v: int(v * 0.55)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(8))
    bb = body.getbbox() or (0, 0, car.width, car.height)  # centre the car itself, not its spark spray
    pos = (int(N / 2 - (bb[0] + bb[2]) / 2), int(N / 2 - (bb[1] + bb[3]) / 2) + 4)
    out.alpha_composite(shadow, (pos[0] + 6, pos[1] + 10))
    solid = body.getchannel("A").point(lambda v: 255 if v > 128 else 0)  # the car alone, not sparks/smoke
    rim = solid.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(1))
    ring = Image.new("RGBA", car.size, OUTLINE + (0,))
    ring.putalpha(rim)
    out.alpha_composite(ring, pos)
    out.alpha_composite(car, pos)
    return out


def monochrome(fg: Image.Image) -> Image.Image:
    a = fg.getchannel("A").point(lambda v: 255 if v > 110 else 0)
    out = Image.new("RGBA", (N, N), (255, 255, 255, 0))
    out.putalpha(a)
    return out


def masked(img: Image.Image, size: int, radius_frac: float) -> Image.Image:
    img = img.resize((size, size), Image.LANCZOS)
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=int(size * 4 * radius_frac), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), m.resize((size, size), Image.LANCZOS))
    return out


def main() -> None:
    render = Image.open(sys.argv[1]).convert("RGBA")
    car_only = Image.open(sys.argv[2]).convert("RGBA")
    out_dir = sys.argv[3].rstrip("/")
    bg = background()
    fg = foreground(render, car_only)
    bg.convert("RGB").save(f"{out_dir}/icon_background_432.png")
    fg.save(f"{out_dir}/icon_foreground_432.png")
    monochrome(fg).save(f"{out_dir}/icon_monochrome_432.png")
    full = bg.copy()
    full.alpha_composite(fg)
    # Legacy icon / project icon: the middle 72/108 of the layers, rounded square.
    inner = full.crop((N // 6, N // 6, N - N // 6, N - N // 6))
    masked(inner, 192, 0.22).save(f"{out_dir}/icon_192.png")
    masked(inner, 512, 0.5).save(f"{out_dir}/icon_preview_512.png")
    print("icon written to", out_dir)


if __name__ == "__main__":
    main()
