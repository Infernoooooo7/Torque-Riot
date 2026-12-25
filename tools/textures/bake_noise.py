#!/usr/bin/env python3
"""Bakes assets/textures/noise/noise.png, the one tileable noise picture of both games (graphics brief, effect 6).
Shaders read it in world space at two scales (src/shaders/noise.gdshaderinc).

r, g, b  Perlin noise in octaves, with lumps of three sizes
a        Voronoi: how far the nearest border between two cells is, the borders bent by noise like cracks in ground

Every channel is spread to one bell curve round 0.5, so a threshold means the same share of the ground in each, and
the lowest values of a are thin lines. Nothing random between runs. Usage: python3 tools/textures/bake_noise.py [out]"""
import sys
import numpy as np
from pathlib import Path
from PIL import Image
from statistics import NormalDist

SIZE = 512
SPREAD = 0.17  # standard deviation of each channel
LUMPS = {"r": 4, "g": 6, "b": 3}  # the biggest ones, across the picture
CELLS = 13
BEND = 0.2  # how far borders wander, in cells


def perlin(period: int, rng: np.random.Generator) -> np.ndarray:
    """One octave of gradient noise that repeats after `period` lumps."""
    turn = rng.random((period, period)) * 2 * np.pi
    gx, gy = np.cos(turn), np.sin(turn)
    at = (np.arange(SIZE) + 0.5) / SIZE * period
    i = np.floor(at).astype(int)
    f = at - i
    fade = f * f * f * (f * (f * 6 - 15) + 10)

    def corner(dy: int, dx: int) -> np.ndarray:
        y, x = (i + dy) % period, (i + dx) % period
        return gx[np.ix_(y, x)] * (f[None, :] - dx) + gy[np.ix_(y, x)] * (f[:, None] - dy)

    u, v = fade[None, :], fade[:, None]
    return (corner(0, 0) * (1 - u) + corner(0, 1) * u) * (1 - v) + (corner(1, 0) * (1 - u) + corner(1, 1) * u) * v


def fbm(period: int, rng: np.random.Generator, finest: int = 128) -> np.ndarray:
    out, gain = np.zeros((SIZE, SIZE)), 1.0
    while period <= finest:
        out += perlin(period, rng) * gain
        period, gain = period * 2, gain * 0.5
    return out


def cracks(rng: np.random.Generator) -> np.ndarray:
    """Distance to the nearest border of a Voronoi pattern, in cells."""
    dots = rng.random((CELLS, CELLS, 2)) * 0.86 + 0.07
    at = (np.arange(SIZE) + 0.5) / SIZE * CELLS
    x = at[None, :] + fbm(CELLS, rng, 64) * BEND * 2
    y = at[:, None] + fbm(CELLS, rng, 64) * BEND * 2
    cx, cy = np.floor(x).astype(int), np.floor(y).astype(int)
    to = []
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            d = dots[(cy + dy) % CELLS, (cx + dx) % CELLS]
            to.append(np.stack([cx + dx + d[..., 0] - x, cy + dy + d[..., 1] - y], -1))
    to = np.stack(to)
    near = np.take_along_axis(to, (to ** 2).sum(-1).argmin(0)[None, ..., None], 0)[0]
    best = np.full((SIZE, SIZE), 9.0)
    for other in to:
        across = other - near
        gap = np.sqrt((across ** 2).sum(-1))
        far = np.where(gap > 1e-6, ((near + other) * 0.5 * across).sum(-1) / np.maximum(gap, 1e-6), 9.0)
        best = np.minimum(best, far)
    return best


def spread(a: np.ndarray) -> np.ndarray:
    """The same picture with its values spread to the bell curve."""
    rank = np.empty(a.size)
    rank[a.ravel().argsort(kind="stable")] = (np.arange(a.size) + 0.5) / a.size
    levels = np.linspace(0.0005, 0.9995, 2000)
    bell = np.array([NormalDist(0.5, SPREAD).inv_cdf(p) for p in levels])
    return np.interp(rank, levels, bell).reshape(a.shape)


def main() -> None:
    root = Path(__file__).resolve().parents[2]
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "assets/textures/noise/noise.png"
    layers = [fbm(p, np.random.default_rng(11 + 7 * k)) for k, p in enumerate(LUMPS.values())]
    layers.append(cracks(np.random.default_rng(41)))
    pic = np.stack([spread(a) for a in layers], -1)
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(np.rint(pic * 255), 1, 255).astype(np.uint8), "RGBA").save(out, optimize=True)
    print(f"{out}: {out.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
