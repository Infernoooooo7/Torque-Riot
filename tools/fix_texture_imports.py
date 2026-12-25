#!/usr/bin/env python3
"""Set mobile-correct import settings on every texture under assets/textures, assets/models/*/textures
(scanned models' maps, 0.14.0) and assets/hdri (run after fetching new assets, then
`$GODOT --headless --path . --import`): GPU-compressed (ETC2/ASTC), mipmaps on, normal maps flagged.
Textures loaded from code are never auto-detected as 3D by Godot, so this is explicit.

Size limits (APK size pass, docs/APK_SIZE.md): the values below must match data/apk_budget.tres;
tests/unit/test_apk_budget.gd checks the imported textures against that file."""
import fnmatch
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
MODEL_TEX_LIMIT = 1024  # px, longest side of scanned-model textures on the phone
ORM_TEX_LIMIT = 512  # px: AO/roughness/metal maps of props and terrain roughness (low-frequency data)
# Hero maps kept at their full limit: guns and the ammo box sit on the car next to the camera; the
# harbor's wet asphalt and the car paint detail (rusty_metal_02) read roughness up close.
FULL_SIZE = ["assets/models/service_pistol/*", "assets/models/bolt_action_rifle_7_62/*",
             "assets/models/ammo_box/*", "assets/textures/asphalt_track/*", "assets/textures/rusty_metal_02/*"]

# Bump maps of things a car drives past in a blink (2.2): half size.
SMALL_PROPS = ["tool_cart", "plastic_crate_01", "barrel_03", "old_tyre", "rusted_wheel_rim_01", "wooden_crate_02",
               "old_military_crate", "industrial_pastic_container", "painted_wooden_bench", "modular_street_seating"]
# Whole pictures for parts no bigger than a hand: a bench's armrests and brackets (2.15).
SMALL_PARTS = ["assets/models/modular_street_seating/textures/*_armrests_*",
               "assets/models/modular_street_seating/textures/*_connectors_*"]
# Four unrelated channels: block compression would smear one into the next (2.15, tests/integration/test_noise.gd).
DATA = ["assets/textures/noise/*"]


def _limit(rel: str) -> int:
    """Longest-side limit for a texture (path relative to the project), 0 = none."""
    is_model = rel.startswith("assets/models/")
    if rel.startswith("assets/textures/") and rel.endswith("_ao.jpg"):
        return ORM_TEX_LIMIT  # soft shade, whoever wears it (2.10)
    if rel.endswith("_orm.jpg"):
        return ORM_TEX_LIMIT  # packed at that size (tools/textures/pack_orm.py)
    if any(fnmatch.fnmatch(rel, g) for g in FULL_SIZE):
        return MODEL_TEX_LIMIT if is_model else 0
    if any(fnmatch.fnmatch(rel, g) for g in SMALL_PARTS):
        return ORM_TEX_LIMIT
    if is_model and "_nor_gl_" in rel and rel.split("/")[2] in SMALL_PROPS:
        return ORM_TEX_LIMIT
    if is_model:
        return ORM_TEX_LIMIT if ("_arm_" in rel or "_rough_" in rel) else MODEL_TEX_LIMIT
    return ORM_TEX_LIMIT if rel.endswith("_roughness.jpg") else 0


def _set(s: str, key: str, value: str) -> str:
    return re.sub(r"^%s=.*$" % re.escape(key), f"{key}={value}", s, flags=re.M)


changed = 0
imports = sorted((ROOT / "assets" / "textures").glob("*/*.import")) + \
    sorted((ROOT / "assets" / "models").glob("*/textures/*.import"))
for imp in imports:
    s = imp.read_text()
    rel = imp.relative_to(ROOT).as_posix()[:-len(".import")]
    new = _set(s, "compress/mode", "0" if any(fnmatch.fnmatch(rel, g) for g in DATA) else "2")
    new = _set(new, "mipmaps/generate", "true")
    new = _set(new, "process/size_limit", str(_limit(rel)))
    if "_normal." in imp.name or "_nor_gl_" in imp.name:
        new = _set(new, "compress/normal_map", "1")
    if imp.name.endswith("_orm.jpg.import"):  # data, not a colour; bumps too fine to see become roughness in the mipmaps
        new = _set(new, "compress/normal_map", "2")
        new = _set(new, "roughness/mode", "3")
        new = _set(new, "roughness/src_normal", '"res://%s"' % rel.replace("_orm.jpg", "_normal.jpg"))
    if new != s:
        imp.write_text(new)
        changed += 1
# Menu pictures are WebP already: keeping them lossless on top of that only costs download (2.2).
for imp in sorted((ROOT / "assets" / "ui" / "art").glob("*.webp.import")):
    s = imp.read_text()
    new = _set(_set(s, "compress/mode", "1"), "compress/lossy_quality", "0.9")
    if new != s:
        imp.write_text(new)
        changed += 1
# Sky panoramas (2K equirect HDR): VRAM-compressed with HDR compression = ASTC 4x4 HDR on the phone
# (BC6H on desktop), 1 byte/px instead of 4 (RGBE9995). Full size and no mipmaps, as before.
for imp in sorted((ROOT / "assets" / "hdri").glob("*.hdr.import")):
    s = imp.read_text()
    new = _set(_set(s, "compress/mode", "2"), "compress/hdr_compression", "2")
    if new != s:
        imp.write_text(new)
        changed += 1
print(f"{changed} texture import(s) updated")
