#!/usr/bin/env python3
"""Pack each ground/wall material's AO, roughness and metal into one linear picture (graphics brief, effect 2):
red = ambient occlusion, green = roughness, blue = metal. Run after fetching a new Poly Haven texture set, then
tools/fix_texture_imports.py and an import. The separate _ao / _roughness files stay out of the APK."""
import pathlib
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "textures"
SIZE = 1024
ROAD_SIZE = 2048
ROADS = {"asphalt_02", "asphalt_track"}  # as in tools/fix_texture_imports.py
METAL = {"rusty_metal_02"}  # bare where it isn't rusty; everything else is stone, earth or snow


def grey(path: pathlib.Path, size: int) -> Image.Image:
    return Image.open(path).convert("L").resize((size, size), Image.LANCZOS)


def metal_mask(albedo: pathlib.Path) -> Image.Image:
    a = np.asarray(Image.open(albedo).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(float) / 255
    sat = (a.max(2) - a.min(2)) / np.maximum(a.max(2), 1e-3)
    return Image.fromarray((np.clip((0.55 - sat) / 0.35, 0, 1) * 255).astype("uint8"))


for d in sorted(p for p in ROOT.iterdir() if (p / f"{p.name}_roughness.jpg").exists()):
    base = d / f"{d.name}_"
    size = ROAD_SIZE if d.name in ROADS else SIZE
    blue = metal_mask(pathlib.Path(f"{base}albedo.jpg")) if d.name in METAL else Image.new("L", (size, size))
    Image.merge("RGB", (grey(pathlib.Path(f"{base}ao.jpg"), size), grey(pathlib.Path(f"{base}roughness.jpg"), size), blue)).save(
        f"{base}orm.jpg", quality=93, subsampling=0)  # full colour resolution: the channels are not a colour
    print(d.name)
