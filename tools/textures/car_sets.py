#!/usr/bin/env python3
"""The cars' shared picture sets that tile (graphics brief 2, effect 2), drawn by numbers (license "original"):
  tread_normal / tread_orm  0.1 m of a tyre's tread: two grooves, slanted slits, sipes, grained rubber (REDLINE)
  paint_normal / paint_orm  2.2 m of lacquer: a fine peel and a slow wave in it; red = occlusion in the dust specks,
                            green = how dull the coat is (0 clean, 1 the roughest the brief allows), blue = 0
Colours come from the player's own paint, so neither set has any. Then tools/fix_texture_imports.py and an import."""
import pathlib
import numpy as np
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "textures" / "cars"
rng = np.random.default_rng(218)

def band(n: int, lo: float, hi: float, squash: float = 1.0) -> np.ndarray:
    """Tiling noise with waves of lo..hi pixels, mean 0, deviation 1; squash > 1 draws it out along x."""
    f = np.fft.fftfreq(n)
    r = np.hypot(f[None, :] * squash, f[:, None])
    keep = np.exp(-(r * lo) ** 2) - np.exp(-(r * hi) ** 2)
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * keep).real
    return (out - out.mean()) / out.std()

def step(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def save(name: str, *channels: np.ndarray) -> None:
    Image.fromarray((np.clip(np.dstack(channels), 0, 1) * 255 + 0.5).astype("uint8")).save(OUT / name, optimize=True)
    print(name, channels[0].shape)

def bumps(h: np.ndarray) -> tuple:
    """Normal map (OpenGL) of a tiling height field in pixels."""
    x = (np.roll(h, 1, 1) - np.roll(h, -1, 1)) / 2
    y = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    l = np.sqrt(x * x + y * y + 1)
    return x / l * .5 + .5, y / l * .5 + .5, 1 / l * .5 + .5

def tread(n: int = 512) -> None:
    v, u = np.mgrid[0:n, 0:n] / n
    def cut(at: np.ndarray, wide: float, soft: float) -> np.ndarray:  # 1 in the cut
        return 1 - step(wide - soft, wide + soft, np.abs((at + .5) % 1 - .5))
    groove = np.maximum(cut(u - .25, .05, .012), cut(u - .75, .05, .012))
    slit = cut((v + np.abs(u - .5) * .9) * 2, .055, .02) * step(.1, .16, np.abs((u + .5) % 1 - .5))
    sipe = cut(v * 6, .05, .03) * (1 - step(.12, .16, np.abs((u + .5) % 1 - .5))) * .5
    deep = np.maximum(np.maximum(groove, slit * .8), sipe)
    grain = band(n, 2, 9)
    save("tread_normal.png", *bumps(-deep * 7 + grain * .22))
    save("tread_orm.png", 1 - .6 * deep, np.clip(.89 + .02 * grain + .06 * deep, .8, 1), np.zeros((n, n)))

def paint(n: int = 2048) -> None:
    lean = [band(n, 4, 12) * .3 + band(n, 90, 380) * .18 for _ in range(2)]
    save("paint_normal.png", .5 + .5 * np.clip(lean[0], -.9, .9), .5 + .5 * np.clip(lean[1], -.9, .9), np.full((n, n), 1.0))
    film = band(n, 60, 420) * .6 + band(n, 10, 90, 7.0) * .45  # blotches, and wiped along the car
    film = step(-.35, 1.7, film)
    hair = step(2.3, 3.2, band(n, 1.2, 3, 30.0)) * .45  # hairlines of the last wash
    dust = step(3.6, 4.4, band(n, 1.5, 4))
    save("paint_orm.png", 1 - .35 * dust, np.clip(film + hair + dust * .8, 0, 1), np.zeros((n, n)))

tread()
paint()
