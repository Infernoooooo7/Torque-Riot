"""The solid things beside the roads of both games (graphics brief 2, effect 1): low meshes that share one 1024 set of
pictures, baked from CC0 Poly Haven scans and three models of our own (cone, plastic barrier, rubble).

    PY=/opt/blender-py/venv/bin/python
    $PY tools/blender/roadside_kit.py <dir with <slug>/<slug>.blend> <tmp dir> [kind ...]

writes <tmp dir>/kit.glb (a mesh per kind, feet at the origin, metres) and assets/textures/roadside/kit_albedo.png,
kit_normal.png, kit_orm.png. Then tools/models/bake_roadside.gd makes assets/models/roadside/<kind>.res of the .glb."""
import math
import pathlib
import random
import sys

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
SIZE = 1024
# kind: (cell x, y from the top, w, h, triangles)
CELLS = {
    "rocks": (0, 0, 512, 512, 330), "log": (512, 0, 512, 256, 170), "block": (512, 256, 512, 256, 110),
    "stones": (0, 512, 256, 256, 190), "tyre": (256, 512, 256, 256, 150), "barrel": (512, 512, 256, 256, 120),
    "crate": (768, 512, 256, 256, 90), "bag": (0, 768, 256, 256, 140), "cone": (256, 768, 256, 256, 0),
    "barrier": (512, 768, 256, 256, 0), "rubble": (768, 768, 256, 256, 0),
}
PAD = 6  # px between islands, so that small copies of the picture don't bleed
SAMPLES = 48
STONE = 0.34  # how much light bare rock throws back (linear), before a world tints it


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.use_scripts_auto_execute = False


def take(src, slug, names):
    """Objects of a scan, by name."""
    path = f"{src}/{slug}/{slug}.blend"
    with bpy.data.libraries.load(path, link=False) as (there, here):
        here.objects = [n for n in names if n in there.objects]
    out = []
    for o in here.objects:
        bpy.context.scene.collection.objects.link(o)
        o.parent = None
        o.rotation_mode = "XYZ"
        out.append(o)
    assert len(out) == len(names), (slug, names)
    return out


def put(o, at=(0, 0, 0), turn=(0, 0, 0), scale=1.0):
    s = scale if isinstance(scale, (tuple, list)) else (scale,) * 3
    o.matrix_world = Matrix.LocRotScale(Vector(at), Euler([math.radians(a) for a in turn]), Vector(s))
    return o


def join(objs):
    for o in bpy.data.objects:
        o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(objs) > 1:
        bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def foot(o, sink=0.0):
    """Middle over the origin, the lowest point at -sink."""
    v = np.array([tuple(p.co) for p in o.data.vertices])
    lo, hi = v.min(0), v.max(0)
    o.data.transform(Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2] - sink)))


# ---------------------------------------------------------------- materials of our own models

def painted(name, rgb, rough, metal=0.0, grain=0.0, scale=9.0, bands=None):
    """A plain material with dirt in it; bands: [(z from, z to, rgb, rough)] replace the colour by height."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    bsdf = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    geo = n.new("ShaderNodeNewGeometry")
    noise = n.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 6.0
    l.new(geo.outputs["Position"], noise.inputs["Vector"])
    col = n.new("ShaderNodeRGB")
    col.outputs[0].default_value = (*rgb, 1)
    out = col.outputs[0]
    z = n.new("ShaderNodeSeparateXYZ")
    l.new(geo.outputs["Position"], z.inputs[0])
    for a, b, c, _r in bands or []:
        up = n.new("ShaderNodeMath")
        up.operation = "GREATER_THAN"
        up.inputs[1].default_value = a
        l.new(z.outputs["Z"], up.inputs[0])
        dn = n.new("ShaderNodeMath")
        dn.operation = "LESS_THAN"
        dn.inputs[1].default_value = b
        l.new(z.outputs["Z"], dn.inputs[0])
        both = n.new("ShaderNodeMath")
        both.operation = "MULTIPLY"
        l.new(up.outputs[0], both.inputs[0])
        l.new(dn.outputs[0], both.inputs[1])
        mix = n.new("ShaderNodeMixRGB")
        l.new(both.outputs[0], mix.inputs[0])
        l.new(out, mix.inputs[1])
        mix.inputs[2].default_value = (*c, 1)
        out = mix.outputs[0]
    ramp = n.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[1].position = 0.62
    lo = 1.0 - grain
    ramp.color_ramp.elements[0].color = (lo * 0.92, lo * 0.86, lo * 0.78, 1)
    ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
    l.new(noise.outputs[0], ramp.inputs[0])
    dirt = n.new("ShaderNodeMixRGB")
    dirt.blend_type = "MULTIPLY"
    dirt.inputs[0].default_value = 1.0
    l.new(out, dirt.inputs[1])
    l.new(ramp.outputs[0], dirt.inputs[2])
    l.new(dirt.outputs[0], bsdf.inputs["Base Color"])
    return m


def solid(name, verts, faces, mat):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(mat)
    return o


def lathe(name, rings, sides, mat, cap=True):
    """rings: [(radius, z)] from the bottom up."""
    v, f = [], []
    for r, z in rings:
        for k in range(sides):
            a = math.tau * k / sides
            v.append((math.cos(a) * r, math.sin(a) * r, z))
    for j in range(len(rings) - 1):
        for k in range(sides):
            a, b = j * sides + k, j * sides + (k + 1) % sides
            f.append((a, b, b + sides, a + sides))
    if cap:
        f.append(tuple(range((len(rings) - 1) * sides, len(rings) * sides)))
    return solid(name, v, f, mat)


def box(name, size, mat, at=(0, 0, 0), turn=(0, 0, 0)):
    x, y, z = (s / 2 for s in size)
    v = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z), (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    o = solid(name, v, f, mat)
    return put(o, at, turn)


def prism(name, outline, long, mat):
    """An outline (y, z) drawn along x."""
    n = len(outline)
    v = [(x, y, z) for x in (-long / 2, long / 2) for y, z in outline]
    f = [(k, (k + 1) % n, (k + 1) % n + n, k + n) for k in range(n)]
    f += [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    o = solid(name, v, f, mat)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return o


# ---------------------------------------------------------------- the kinds: (low mesh, what it is baked from)

def build(kind, src):
    rnd = random.Random(kind)
    if kind == "rocks":
        a = put(take(src, "namaqualand_boulder_05", ["namaqualand_boulder_05_LOD1"])[0], (-0.2, 0, 0.0), (6, 0, 12), 1.25)
        b = put(take(src, "rock_07", ["rock_07_LOD0"])[0], (0.85, 0.38, 0.06), (8, -12, 70), 2.6)
        c = put(take(src, "rock_07", ["rock_07_LOD1"])[0], (-0.75, -0.62, 0.0), (185, 8, 20), 1.7)
        return reduced([a, b, c], [0.62, 0.23, 0.15], CELLS[kind][4], 0.1)
    if kind == "stones":
        objs, share = [], []
        spots = [(0.0, 0.0, 4.6), (0.55, 0.22, 3.2), (-0.48, 0.34, 3.6), (0.2, -0.52, 2.8), (-0.42, -0.36, 2.4)]
        for k, (x, y, s) in enumerate(spots):
            o = take(src, "namaqualand_stones_01", ["namaqualand_stones_01_%s_LOD1" % "bceda"[k]])[0]
            objs.append(put(o, (x, y, 0.0), (rnd.uniform(-20, 20), rnd.uniform(-20, 20), rnd.uniform(0, 360)), s))
            share.append([0.28, 0.2, 0.2, 0.17, 0.15][k])
        return reduced(objs, share, CELLS[kind][4], 0.06, settle=True)
    if kind == "log":
        return wrapped(join([put(take(src, "dead_tree_trunk_02", ["dead_tree_trunk_02_LOD1"])[0], scale=0.8)]), 9, 8, 0.1)
    if kind == "block":
        o = put(take(src, "concrete_road_barrier", ["concrete_road_barrier_LOD1"])[0], scale=1.15)
        return reduced([o], [1.0], CELLS[kind][4], 0.0)
    if kind == "tyre":
        o = put(take(src, "old_tyre", ["old_tyre"])[0], turn=(90, 0, 0), scale=1.1)
        return reduced([o], [1.0], CELLS[kind][4], 0.0)
    if kind == "barrel":
        return reduced([put(take(src, "barrel_03", ["barrel_03"])[0])], [1.0], CELLS[kind][4], 0.0)
    if kind == "crate":
        return reduced(take(src, "wooden_crate_02", ["wooden_crate_02_crate", "wooden_crate_02_lid"]), [0.7, 0.3], CELLS[kind][4], 0.0)
    if kind == "bag":
        return reduced([put(take(src, "trashbag", ["trashbag"])[0], scale=1.15)], [1.0], CELLS[kind][4], 0.03)
    if kind == "cone":
        orange = painted("cone_body", (0.95, 0.13, 0.012), 0.55, grain=0.28, bands=[(0.27, 0.36, (0.86, 0.86, 0.84), 0.4), (0.45, 0.6, (0.86, 0.86, 0.84), 0.4)])
        rubber = painted("cone_foot", (0.025, 0.025, 0.027), 0.85, grain=0.4)
        made = []
        for sides in (10, 40):
            body = lathe("body%d" % sides, [(0.155, 0.045), (0.135, 0.09), (0.035, 0.735)], sides, orange)
            plate = box("plate%d" % sides, (0.42, 0.42, 0.045), rubber, (0, 0, 0.0225))
            made.append(join([body, plate]))
        return made[0], made[1]
    if kind == "barrier":
        shell = painted("barrier_shell", (0.86, 0.85, 0.83), 0.5, grain=0.3, scale=5.0)
        dark = painted("barrier_dark", (0.05, 0.05, 0.05), 0.8)
        side = [(-0.24, 0.0), (0.24, 0.0), (0.24, 0.16), (0.13, 0.36), (0.1, 0.84), (-0.1, 0.84), (-0.13, 0.36), (-0.24, 0.16)]
        low = prism("low", side, 1.2, shell)
        high = [prism("high", side, 1.2, shell)]
        for x in (-0.4, 0.0, 0.4):  # moulded ribs and the gaps for a forklift: only in the pictures
            for y in (-1, 1):
                high.append(box("rib", (0.09, 0.05, 0.46), shell, (x, y * 0.112, 0.6), (y * -3.5, 0, 0)))
        for x in (-0.3, 0.3):
            high.append(box("gap", (0.24, 0.5, 0.09), dark, (x, 0, 0.05)))
        high.append(box("cap", (0.16, 0.12, 0.03), dark, (0.42, 0, 0.84)))
        return join([low]), join(high)
    if kind == "rubble":
        brick = painted("brick", (0.42, 0.13, 0.075), 0.92, grain=0.5, scale=14.0)
        wood = painted("wood", (0.31, 0.2, 0.115), 0.85, grain=0.55, scale=22.0)
        grey = painted("lump", (0.36, 0.35, 0.33), 0.95, grain=0.35, scale=8.0)
        parts = []
        for k in range(8):
            a = rnd.uniform(0, 360)
            r = rnd.uniform(0.0, 0.5)
            flat = k < 6
            parts.append(box("b%d" % k, (0.22 * rnd.choice([1.0, 1.0, 0.55]), 0.105, 0.068), brick,
                             (math.cos(a) * r, math.sin(a) * r, 0.034 if flat else 0.09), (0 if flat else 24, 0, a)))
        parts.append(box("p0", (1.35, 0.13, 0.028), wood, (0.05, 0.22, 0.075), (0, 5, 17)))
        parts.append(box("p1", (0.95, 0.11, 0.028), wood, (-0.1, -0.2, 0.05), (4, -4, -38)))
        parts.append(box("l0", (0.3, 0.24, 0.16), grey, (0.36, -0.32, 0.06), (14, 9, 30)))
        copy = [solid("h", [tuple(v.co) for v in p.data.vertices], [tuple(f.vertices) for f in p.data.polygons], p.data.materials[0]) for p in parts]
        for h, p in zip(copy, parts):
            h.matrix_world = p.matrix_world.copy()
        return join(parts), join(copy)
    raise KeyError(kind)


def reduced(objs, share, tris, sink, settle=False):
    """A light copy of some scans, each with its share of the triangles, and the scans themselves as one mesh."""
    lows = []
    if settle:  # each on the ground by itself, a little into it
        bpy.context.view_layer.update()
        for o in objs:
            z = min((o.matrix_world @ v.co).z for v in o.data.vertices)
            o.matrix_world = Matrix.Translation((0, 0, -z - sink * 0.6)) @ o.matrix_world
    for o, s in zip(objs, share):
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.scene.collection.objects.link(c)
        have = sum(len(p.vertices) - 2 for p in c.data.polygons)
        for x in bpy.data.objects:
            x.select_set(False)
        bpy.context.view_layer.objects.active = c
        c.select_set(True)
        weld = c.modifiers.new("w", "WELD")
        weld.merge_threshold = 0.0004
        d = c.modifiers.new("d", "DECIMATE")
        d.ratio = min(1.0, tris * s / have)
        d.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="w")
        bpy.ops.object.modifier_apply(modifier="d")
        lows.append(c)
    low, high = join(lows), join(objs)
    v = np.array([tuple(p.co) for p in low.data.vertices])
    lo, hi = v.min(0), v.max(0)
    back = Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2] - (0.0 if settle else sink)))
    if settle:
        back = Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, 0))
    low.data.transform(back)
    high.data.transform(back)
    return low, high


def wrapped(high, sides, rings, sink):
    """A tube pulled tight round a long thing that lies along x, with its pictures in clean strips."""
    v = np.array([tuple(p.co) for p in high.data.vertices])
    lo, hi = v.min(0), v.max(0)
    xs = np.linspace(lo[0] + 0.02 * (hi[0] - lo[0]), hi[0] - 0.02 * (hi[0] - lo[0]), rings)
    verts, faces, uvs = [], [], []
    for x in xs:
        near = v[np.abs(v[:, 0] - x) < 0.09 * (hi[0] - lo[0])]
        mid, r = np.median(near, 0), np.percentile(np.linalg.norm(near[:, 1:] - np.median(near, 0)[1:], axis=1), 80)
        for k in range(sides):
            a = math.tau * k / sides
            verts.append((x, mid[1] + math.cos(a) * r * 1.25, mid[2] + math.sin(a) * r * 1.25))
    for j in range(rings - 1):
        for k in range(sides):
            a, b = j * sides + k, j * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
            u0, u1, v0, v1 = 0.8 * j / (rings - 1), 0.8 * (j + 1) / (rings - 1), k / sides, (k + 1) / sides
            uvs += [(u0, v0), (u0, v1), (u1, v1), (u1, v0)]
    for end, at in ((0, 0.25), ((rings - 1) * sides, 0.75)):
        ring = list(range(end, end + sides))
        order = list(range(sides)) if end else list(reversed(range(sides)))
        faces.append(tuple(ring[k] for k in order))
        uvs += [(0.9 + 0.085 * math.cos(math.tau * k / sides), at + 0.2 * math.sin(math.tau * k / sides)) for k in order]
    low = solid("log_low", verts, faces, bpy.data.materials.new("x"))
    wrap = low.modifiers.new("s", "SHRINKWRAP")
    wrap.target = high
    wrap.wrap_method = "NEAREST_SURFACEPOINT"
    for x in bpy.data.objects:
        x.select_set(x == low)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.modifier_apply(modifier="s")
    layer = low.data.uv_layers.new(name="UVMap")
    for d, uv in zip(layer.data, uvs):
        d.uv = (0.01 + uv[0] * 0.98, 0.02 + uv[1] * 0.96)
    low["unwrapped"] = True
    v = np.array([tuple(p.co) for p in low.data.vertices])
    back = Matrix.Translation((-(v[:, 0].min() + v[:, 0].max()) / 2, -np.median(v[:, 1]), -np.percentile(v[:, 2], 8) - sink))
    low.data.transform(back)
    high.data.transform(back)
    return low, high


# ---------------------------------------------------------------- baking

def unwrap(low, w, h):
    for o in bpy.data.objects:
        o.select_set(o == low)
    bpy.context.view_layer.objects.active = low
    while low.data.uv_layers:
        low.data.uv_layers.remove(low.data.uv_layers[0])
    low.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=0.0, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = low.data.uv_layers[0].data
    for d in uv:  # a cell twice as wide as high: islands are packed squeezed, and come out even
        d.uv = (d.uv[0] * h / w, d.uv[1])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=(w == h), scale=True, margin_method="FRACTION", margin=PAD / min(w, h))
    bpy.ops.object.mode_set(mode="OBJECT")


def show(mat, what):
    """The material gives off its own colour, or (1, roughness, metal), so that a bake without light reads it."""
    n, l = mat.node_tree.nodes, mat.node_tree.links
    bsdf = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    end = next(x for x in n if x.type == "OUTPUT_MATERIAL" and x.is_active_output)
    old = end.inputs["Surface"].links[0].from_socket
    e = n.new("ShaderNodeEmission")

    def wire(name, to):
        s = bsdf.inputs[name]
        if s.is_linked:
            l.new(s.links[0].from_socket, to)
        elif s.type == "RGBA":
            to.default_value = s.default_value
        else:
            to.default_value = s.default_value

    if what == "albedo":
        wire("Base Color", e.inputs["Color"])
    else:
        c = n.new("ShaderNodeCombineColor")
        c.inputs[0].default_value = 1.0
        wire("Roughness", c.inputs[1])
        wire("Metallic", c.inputs[2])
        l.new(c.outputs[0], e.inputs["Color"])
    l.new(e.outputs[0], end.inputs["Surface"])
    return lambda: l.new(old, end.inputs["Surface"])


def bake(low, high, w, h, reach):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    mat = bpy.data.materials.new("low")
    mat.use_nodes = True
    low.data.materials.clear()
    low.data.materials.append(mat)
    for p in low.data.polygons:
        p.material_index = 0
        p.use_smooth = True
    low.data.set_sharp_from_angle(angle=math.radians(48))
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    mat.node_tree.nodes.active = tex
    for o in bpy.data.objects:
        o.hide_render = o not in (low, high)
        o.select_set(o in (low, high))
    bpy.context.view_layer.objects.active = low
    out = {}
    mats = [m for m in high.data.materials if m]
    for what, kind, samples in (("albedo", "EMIT", 4), ("rm", "EMIT", 4), ("normal", "NORMAL", 8), ("ao", "AO", SAMPLES)):
        img = bpy.data.images.new(what, w, h, alpha=False, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        tex.image = img
        undo = [show(m, what) for m in mats] if kind == "EMIT" else []
        sc.cycles.samples = samples
        sc.render.bake.margin = 8
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=reach, max_ray_distance=reach * 2.5, margin=8, normal_space="TANGENT")
        for u in undo:
            u()
        out[what] = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, :3].copy()
    return out


def filled(a, mask):
    """Where nothing was baked: the mean of what was, so that small copies of the picture keep their colour."""
    a = a.copy()
    a[~mask] = a[mask].mean(0)
    return a


def neutral(a, mask):
    """Stone every world can tint its own way: grey with a hint of its colour, and without the light and dark a scan
    keeps from the day it was made (no light in the colour picture)."""
    lum = a @ np.array([0.2126, 0.7152, 0.0722], np.float32)

    def blur(x, r=20):
        for axis in (0, 1, 0, 1):
            wide = np.pad(x, [(r + 1, r) if k == axis else (0, 0) for k in (0, 1)], mode="edge").cumsum(axis)
            n = x.shape[axis]
            x = (np.take(wide, range(2 * r + 1, n + 2 * r + 1), axis) - np.take(wide, range(n), axis)) / (2 * r + 1)
        return x

    broad = blur((lum * mask).astype(np.float64)) / np.maximum(blur(mask.astype(np.float64)), 1e-3)
    grain = np.clip(lum / np.maximum(broad, 1e-3), 0.35, 2.2)
    hue = np.clip(a / np.maximum(lum, 1e-3)[..., None], 0, 2.5)
    return np.clip(STONE * grain[..., None] * (1.0 + (hue - 1.0) * 0.3), 0, 1)


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * np.power(a, 1 / 2.4) - 0.055)


def main():
    from PIL import Image
    src, tmp = sys.argv[1], pathlib.Path(sys.argv[2])
    only = sys.argv[3:]
    tmp.mkdir(parents=True, exist_ok=True)
    for kind, (x, y, w, h, _t) in CELLS.items():
        if only and kind not in only:
            continue
        clear()
        low, high = build(kind, src)
        if not low.get("unwrapped"):
            unwrap(low, w, h)
        got = bake(low, high, w, h, {"log": 0.12, "rocks": 0.05, "block": 0.05, "barrier": 0.05}.get(kind, 0.03))
        mask = got["rm"][..., 0] > 0.5
        orm = filled(np.stack([got["ao"][..., 0], got["rm"][..., 1], got["rm"][..., 2]], -1), mask)
        if kind in ("rocks", "stones"):
            got["albedo"] = neutral(got["albedo"], mask)
        Image.fromarray((srgb(filled(got["albedo"], mask)) * 255 + 0.5).astype(np.uint8)).save(tmp / f"{kind}_albedo.png")
        Image.fromarray((np.clip(got["normal"], 0, 1) * 255 + 0.5).astype(np.uint8)).save(tmp / f"{kind}_normal.png")
        Image.fromarray((np.clip(orm, 0, 1) * 255 + 0.5).astype(np.uint8)).save(tmp / f"{kind}_orm.png")
        for d in low.data.uv_layers[0].data:  # into its place in the shared picture
            d.uv = ((x + d.uv[0] * w) / SIZE, 1.0 - (y + (1.0 - d.uv[1]) * h) / SIZE)
        low.name = kind
        low.data.name = kind
        for o in bpy.data.objects:
            o.select_set(o == low)
        bpy.ops.export_scene.gltf(filepath=str(tmp / f"{kind}.glb"), use_selection=True, export_materials="NONE", export_tangents=True, export_yup=True)
        dims = low.dimensions
        print("KIT %s: %d triangles, %.2f x %.2f x %.2f m" % (kind, sum(len(p.vertices) - 2 for p in low.data.polygons), dims.x, dims.y, dims.z), flush=True)
    sheets = {k: Image.new("RGB", (SIZE, SIZE), c) for k, c in (("albedo", (96, 92, 86)), ("normal", (128, 128, 255)), ("orm", (255, 220, 0)))}
    for kind, (x, y, _w, _h, _t) in CELLS.items():
        for k, s in sheets.items():
            p = tmp / f"{kind}_{k}.png"
            if p.exists():
                s.paste(Image.open(p), (x, y))
    end = ROOT / "assets/textures/roadside"
    end.mkdir(parents=True, exist_ok=True)
    for k, s in sheets.items():
        s.save(end / f"kit_{k}.png")


if __name__ == "__main__":
    main()
