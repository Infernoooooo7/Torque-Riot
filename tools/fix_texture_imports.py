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
MODEL_TEX_LIMIT = 1024  # px, longest side of what stands about (graphics brief 2: 1K for props, 2K for the road and the cars)
CAR_PARTS = ["assets/models/rusted_wheel_rim_01/*", "assets/models/service_pistol/*", "assets/models/bolt_action_rifle_7_62/*"]  # and the guns on them
CAR_TEX_LIMIT = 2048
ORM_TEX_LIMIT = 1024  # px: AO/roughness/metal maps (low-frequency data)
ROADS = ["asphalt_02", "asphalt_track"]  # their packed maps are 2K: the road fills half the screen
LEFT_OUT_LIMIT = 512  # px: the separate AO and roughness pictures, not in the APK
# Whole pictures for parts no bigger than a hand: a bench's armrests and brackets (2.15).
SMALL_PARTS = ["assets/models/modular_street_seating/textures/*_armrests_*",
               "assets/models/modular_street_seating/textures/*_connectors_*"]
# Four unrelated channels: block compression would smear one into the next (2.15, tests/integration/test_noise.gd).
DATA = ["assets/textures/noise/*"]


def _limit(rel: str) -> int:
    """Longest-side limit for a texture (path relative to the project), 0 = none."""
    if rel.startswith("assets/textures/"):
        if rel.endswith("_ao.jpg") or rel.endswith("_roughness.jpg"):
            return LEFT_OUT_LIMIT
        if rel.endswith("_orm.jpg") and rel.split("/")[2] not in ROADS:
            return ORM_TEX_LIMIT  # packed at that size (tools/textures/pack_orm.py)
        return 0
    if any(fnmatch.fnmatch(rel, g) for g in SMALL_PARTS) or "_arm_" in rel or "_rough_" in rel:
        return ORM_TEX_LIMIT
    return CAR_TEX_LIMIT if any(fnmatch.fnmatch(rel, g) for g in CAR_PARTS) else MODEL_TEX_LIMIT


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
    normal = "_normal." in imp.name or "_nor_gl_" in imp.name
    if normal:
        new = _set(new, "compress/normal_map", "1")
    # ASTC 4x4 for colours and packed maps; bumps stay ETC2 RG11 (each channel by itself, the same size)
    new = _set(new, "compress/high_quality", "false" if normal or any(fnmatch.fnmatch(rel, g) for g in DATA) else "true")
    if imp.name.endswith("_orm.png.import"):
        new = _set(new, "compress/normal_map", "2")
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
# An 8K sky is fetched without its import settings (neither is in git): those of its 2K picture.
for big in sorted((ROOT / "assets" / "hdri").glob("*_8k.hdr")):
    imp = big.with_name(big.name + ".import")
    if not imp.exists():
        params = big.with_name(big.name.replace("_8k", "_2k") + ".import").read_text().split("[params]")[1]
        imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"\n\n[params]%s'
                       % (big.relative_to(ROOT).as_posix(), params))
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
