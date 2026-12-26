"""The plants beside the roads of both games (graphics brief 2, effect 1): eight pictures in one atlas, drawn from CC0 Poly
Haven models by Cycles in even light, like the tree cards (tools/redline/render_trees.py).

    PY=/opt/blender-py/venv/bin/python
    $PY tools/blender/roadside_plants.py <dir with <slug>/<slug>.blend> <tmp dir> [card ...]

writes assets/textures/roadside/plants.png (cells of 512 x 256; how many metres each shows: CARDS and data/roadside.tres)."""
import math
import pathlib
import random
import sys

import bpy
from mathutils import Euler, Matrix, Vector

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
CELL = (512, 256)  # px; a picture is wider than high, so it is drawn even and then pressed into its cell
SIZE = 1024
# card: (column, row, metres wide, metres high, [(slug, objects, how many, how far from the middle, scale from .. to, lean)])
CARDS = {
    "bush": (0, 0, 2.2, 1.45, [("shrub_02", ["shrub_02_a_LOD0", "shrub_02_b_LOD0", "shrub_02_d_LOD0"], 11, 0.55, 0.75, 1.1, 8)]),
    "leafy": (1, 0, 1.45, 0.86, [("shrub_04", ["shrub_04_c_LOD0", "shrub_04_d_LOD0", "shrub_04_b_LOD0"], 30, 0.5, 2.0, 3.2, 14)]),
    "scrub": (0, 1, 1.6, 0.98, [("wild_rooibos_bush", ["wild_rooibos_bush_a", "wild_rooibos_bush_b", "wild_rooibos_bush_c"], 7, 0.36, 1.2, 1.8, 10)]),
    "twigs": (1, 1, 1.35, 0.8, [("dry_branches_medium_01", ["dry_branches_medium_01_a", "dry_branches_medium_01_b", "dry_branches_medium_01_c"], 17, 0.2, 0.7, 1.05, 90)]),
    "fern": (0, 2, 1.7, 0.72, [("fern_02", ["fern_02_b", "fern_02_c", "fern_02_a"], 9, 0.42, 1.0, 1.5, 10)]),
    "weeds": (1, 2, 1.15, 0.78, [("shrub_03", ["shrub_03_a_LOD0", "shrub_03_b_LOD0", "shrub_03_c_LOD0"], 14, 0.42, 1.1, 1.8, 12),
                                ("nettle_plant", ["nettle_plant_tall_a_LOD0", "nettle_plant_tall_b_LOD0"], 16, 0.44, 2.2, 3.3, 10)]),
    "tuft": (0, 3, 1.45, 0.86, [("grass_medium_02", ["grass_medium_02_d", "grass_medium_02_e", "grass_medium_02_c"], 34, 0.42, 1.3, 2.1, 8)]),
    "flowers": (1, 3, 1.2, 0.6, [("grass_medium_02", ["grass_medium_02_c", "grass_medium_02_b"], 22, 0.45, 1.0, 1.6, 8),
                                 ("flower_gazania", ["flower_gazania_f_LOD0", "flower_gazania_g_LOD0", "flower_gazania_h_LOD0"], 15, 0.46, 1.3, 1.9, 10),
                                 ("dandelion_01", ["dandelion_01_a_LOD1", "dandelion_01_b_LOD1"], 9, 0.45, 1.4, 1.9, 8)]),
}

def take(src, slug, names):
    with bpy.data.libraries.load(f"{src}/{slug}/{slug}.blend", link=False) as (there, here):
        here.objects = [n for n in names if n in there.objects]
    out = [o for o in here.objects if o]
    assert len(out) == len(names), (slug, names)
    return out


def scene(card, src):
    rnd = random.Random(card)
    for slug, names, count, wide, lo, hi, lean in CARDS[card][4]:
        kinds = take(src, slug, names)
        for k in range(count):
            o = kinds[k % len(kinds)].copy()
            bpy.context.scene.collection.objects.link(o)
            o.parent = None
            a = math.tau * (k * 0.381966 + rnd.uniform(-0.05, 0.05))
            r = wide * math.sqrt((k + 0.3) / count)
            s = o.scale.x * rnd.uniform(lo, hi) * (1.0 - 0.25 * r / max(wide, 1e-3))
            if lean == 90:  # branches lie along y in the scan: stand them up, fanned out
                turn = Euler((math.radians(rnd.uniform(38, 88)), 0, a), "XYZ").to_matrix().to_4x4()
            else:
                turn = Euler((math.radians(rnd.uniform(-lean, lean)), math.radians(rnd.uniform(-lean, lean)), rnd.uniform(0, math.tau)), "XYZ").to_matrix().to_4x4()
            o.matrix_world = Matrix.Translation((math.cos(a) * r, math.sin(a) * r * 0.8, 0)) @ turn @ Matrix.Scale(s, 4)


def draw(card, src, tmp):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.use_scripts_auto_execute = False
    scene(card, src)
    sc = bpy.context.scene
    wide, high = CARDS[card][2:4]
    bpy.context.view_layer.update()
    top = 0.0
    side = 0.0
    for o in sc.objects:
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c)
            top, side = max(top, p.z), max(side, abs(p.x))
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = wide
    cam.location = (0, -20, high * 0.488)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    sc.camera = cam
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (1, 1, 1, 1)
    bg.inputs[1].default_value = 1.15
    sc.world = w
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 3
    sc.cycles.transparent_max_bounces = 32
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = CELL[0] * 2, round(CELL[0] * 2 * high / wide)
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = f"{tmp}/{card}.png"
    bpy.ops.render.render(write_still=True)
    print("PLANT %s: picture %.2f x %.2f m, plant %.2f m high, %.2f m wide" % (card, wide, high, top, side * 2), flush=True)


def pack(tmp):
    """Into the atlas; under the see-through pixels the plant's own mean colour, so no edge turns dark or white."""
    import numpy as np
    from PIL import Image
    w, h = CELL
    sheet = np.zeros((SIZE, SIZE, 4), np.float32)
    for card, (x, y, *_r) in CARDS.items():
        a = np.asarray(Image.open(f"{tmp}/{card}.png").convert("RGBa").resize(CELL, Image.LANCZOS).convert("RGBA"), np.float32) / 255.0
        solid = a[..., 3] > 0.6
        mean = a[solid][:, :3].mean(0)
        k = np.clip(a[..., 3:] * 1.6, 0, 1)
        a[..., :3] = a[..., :3] * k + mean * (1 - k)
        for edge in (np.s_[:3, :], np.s_[:, :3], np.s_[:, -3:]):
            a[edge][..., 3] = 0  # nothing touches the neighbour's cell
        sheet[y * h:(y + 1) * h, x * w:(x + 1) * w] = a
    end = ROOT / "assets/textures/roadside"
    end.mkdir(parents=True, exist_ok=True)
    Image.fromarray((sheet * 255 + 0.5).astype(np.uint8)).save(end / "plants.png")


if __name__ == "__main__":
    out = pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    for name in (sys.argv[3:] or CARDS):
        draw(name, sys.argv[1], out)
    pack(out)
