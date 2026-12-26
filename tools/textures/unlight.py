#!/usr/bin/env python3
"""Take the shade out of a ground picture's colours (graphics brief 2, effect 2): where the hollows are dark in the colour as
well as in the occlusion map, the game would darken them twice, and that dark would stay when the sun moves. Fits how much
the brightness follows the occlusion (in stops) and divides just that out. Pictures that don't follow it are left alone, so
running it again changes nothing. Run after tools/fetch_assets.py, before tools/textures/pack_orm.py."""
import pathlib
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "textures"
FOLLOWS = 0.3  # correlation from which a picture is cleaned
STEEPEST = 2.0  # stops of colour per stop of shade: more is chance, the occlusion map is all but flat
MOST = 1.0  # stops up or down
FIT = 256  # px the fit is made at: finer than that is grain, which the eye runs together

def lum(img: Image.Image) -> np.ndarray:
    a = np.asarray(img, np.float32) / 255
    return (a ** 2.2) @ np.array([.2126, .7152, .0722], np.float32)

for d in sorted(p for p in ROOT.iterdir() if (p / f"{p.name}_ao.jpg").exists()):
    path = d / f"{d.name}_albedo.jpg"
    img = Image.open(path).convert("RGB")
    shade = Image.open(d / f"{d.name}_ao.jpg").convert("L")
    small = np.log2(np.maximum(lum(img.resize((FIT, FIT), Image.BOX)), 1e-3))
    s = np.log2(np.maximum(np.asarray(shade.resize((FIT, FIT), Image.BOX), np.float32) / 255, 0.05))
    r = np.corrcoef(small.ravel(), s.ravel())[0, 1]
    slope = r * small.std() / s.std()
    if r < FOLLOWS or slope > STEEPEST:
        print(f"{d.name}: {r:.2f}, slope {slope:.1f}, left alone")
        continue
    full = np.log2(np.maximum(np.asarray(shade.resize(img.size, Image.BICUBIC), np.float32) / 255, 0.05))
    gain = 2 ** np.clip(-slope * (full - s.mean()), -MOST, MOST)
    a = (np.asarray(img, np.float32) / 255) ** 2.2 * gain[..., None]
    a *= lum(img).mean() / (a @ np.array([.2126, .7152, .0722], np.float32)).mean()  # as bright as before
    out = Image.fromarray((np.clip(a, 0, 1) ** (1 / 2.2) * 255 + 0.5).astype("uint8"))
    out.save(path, quality=94, subsampling=0)
    after = np.log2(np.maximum(lum(out.resize((FIT, FIT), Image.BOX)), 1e-3))
    print(f"{d.name}: {r:.2f} -> {np.corrcoef(after.ravel(), s.ravel())[0, 1]:.2f}, slope {slope:.2f}")
