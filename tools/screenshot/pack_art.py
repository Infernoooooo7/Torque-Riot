#!/usr/bin/env python3
"""Crop, lift the contrast of and compress key_art.gd's pictures into assets/ui/art/*.webp.

usage: pack_art.py [name ...]  (reads builds/shots/art; skips pictures that aren't rendered yet)
"""
import os
import sys
from PIL import Image, ImageEnhance

SRC, OUT = "builds/shots/art", "assets/ui/art"
WIDE, HALF = (640, 360), (1200, 900)
# out name: (source, size, (contrast, brightness, saturation), horizontal focus 0..1, crop zoom)
ART = {
    "launch_riot": ("battle_0b", HALF, (1.12, 0.86, 1.18), 0.45, 1.0),
    "launch_redline": ("redline_0a", HALF, (1.05, 1.15, 1.08), 0.5, 1.0),
    "mode_battle": ("battle_0a", WIDE, (1.15, 0.95, 1.2), 0.5, 1.2),
    "mode_race": ("race_desert_0a", WIDE, (1.3, 1.25, 1.35), 0.45, 1.25),
    "mode_trial": ("trial_sakura_0b", WIDE, (1.35, 1.25, 1.4), 0.55, 1.3),
    "mode_daily": ("race_volcano_0b", WIDE, (1.15, 2.0, 1.1), 0.45, 1.35),
    "mode_wifi": ("map_galactic_0a", WIDE, (1.15, 1.25, 1.2), 0.6, 1.15),
    "rl_career": ("rl_costa_0a", WIDE, (1.08, 1.05, 1.1), 0.5, 1.1),
    "rl_quick": ("redline_0b", WIDE, (1.05, 1.15, 1.1), 0.5, 1.1),
    "rl_wifi": ("rl_glacier_0c", WIDE, (1.08, 1.05, 1.1), 0.5, 1.0),
    "rl_garage": ("rl_garage", WIDE, (1.1, 1.15, 1.1), 0.5, 1.0),
    "rl_neon_bay": ("redline_0a", WIDE, (1.05, 1.15, 1.1), 0.5, 1.0),
    "rl_costa_alta": ("rl_costa_0b", WIDE, (1.08, 1.05, 1.1), 0.5, 1.0),
    "rl_glacier_pass": ("rl_glacier_0a", WIDE, (1.08, 1.05, 1.1), 0.5, 1.0),
    "rl_red_mesa": ("rl_red_mesa", WIDE, (1.04, 1.06, 1.0), 0.5, 1.0),
    "rl_sakura_heights": ("rl_sakura_heights", WIDE, (1.06, 1.0, 1.06), 0.5, 1.0),
    "rl_crown_city": ("rl_crown_city", WIDE, (1.06, 1.04, 1.06), 0.5, 1.0),
    "rl_free_ride": ("rl_free_ride", WIDE, (1.05, 1.12, 1.08), 0.5, 1.25),
    "rl_arcade": ("drift_1c", WIDE, (1.05, 1.2, 1.1), 0.5, 1.15),
    "rl_knockout": ("rl_knockout", WIDE, (1.08, 1.05, 1.1), 0.45, 1.1),
    "rl_speed_trap": ("trap_1b", WIDE, (1.08, 1.05, 1.1), 0.5, 1.05),
    "rl_drift_attack": ("drift_1b", WIDE, (1.05, 1.2, 1.1), 0.5, 1.15),
    "rl_stunt_run": ("rl_stunt_run", WIDE, (1.08, 1.05, 1.1), 0.72, 1.45),
    "rl_blue_lights": ("rl_blue_lights", WIDE, (1.04, 1.03, 1.06), 0.6, 1.15),
    "rl_wreck_run": ("rl_wreck_run", WIDE, (1.08, 1.05, 1.1), 0.62, 1.15),
    "rl_time_trial": ("rl_time_trial", WIDE, (1.08, 1.12, 1.1), 0.62, 1.5),
    "rl_beat_the_clock": ("clock_1b", WIDE, (1.08, 1.08, 1.1), 0.5, 1.1),
}
for m in "neon_bay costa_alta glacier_pass crown_city desert galactic harbor jungle neon sakura scrapyard underwater volcano winter".split():
    ART["map_" + m] = ("map_%s_0%s" % (m, "b" if m == "winter" else "a"), WIDE, (1.12, 1.3 if m in ("harbor", "volcano") else 1.1, 1.15), 0.5, 1.6 if m == "winter" else 1.05)

os.makedirs(OUT, exist_ok=True)
missing, total = [], 0
for name, (src, size, (con, bri, sat), focus, zoom) in ART.items():
    if sys.argv[1:] and name not in sys.argv[1:]:
        continue
    path = f"{SRC}/{src}.png"
    if not os.path.exists(path):
        missing.append(name)
        continue
    im = Image.open(path).convert("RGB")
    k = max(size[0] / im.width, size[1] / im.height) * zoom
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = round((im.width - size[0]) * focus), round((im.height - size[1]) * 0.55)
    im = im.crop((x, y, x + size[0], y + size[1]))
    for tool, v in ((ImageEnhance.Brightness, bri), (ImageEnhance.Contrast, con), (ImageEnhance.Color, sat)):
        im = tool(im).enhance(v)
    im.save(f"{OUT}/{name}.webp", quality=84, method=6)
    total += os.path.getsize(f"{OUT}/{name}.webp")
print("packed %d pictures, %.0f KB; not rendered yet: %s" % (len(ART) - len(missing), total / 1024, " ".join(missing) or "none"))
