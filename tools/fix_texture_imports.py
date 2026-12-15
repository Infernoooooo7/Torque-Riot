#!/usr/bin/env python3
"""Set mobile-correct import settings on every texture under assets/textures and assets/models/*/textures
(scanned models' maps, 0.14.0) (run after fetching new
assets, then `$GODOT --headless --path . --import`): GPU-compressed (ETC2/ASTC), mipmaps on, normal
maps flagged. Textures loaded from code are never auto-detected as 3D by Godot, so this is explicit."""
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
changed = 0
imports = sorted((ROOT / "assets" / "textures").glob("*/*.import")) + \
    sorted((ROOT / "assets" / "models").glob("*/textures/*.import"))
for imp in imports:
    s = imp.read_text()
    new = re.sub(r"^compress/mode=\d+", "compress/mode=2", s, flags=re.M)
    new = re.sub(r"^mipmaps/generate=\w+", "mipmaps/generate=true", new, flags=re.M)
    if "_normal." in imp.name or "_nor_gl_" in imp.name:
        new = re.sub(r"^compress/normal_map=\d+", "compress/normal_map=1", new, flags=re.M)
    if new != s:
        imp.write_text(new)
        changed += 1
print(f"{changed} texture import(s) updated")
