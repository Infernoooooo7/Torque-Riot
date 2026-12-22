"""Build REDLINE cars: python tools/blender/build.py car_id [...] [--out=dir] [--cell=0.009] [--draft]
Writes assets/models/redline/<id>.glb (nodes and surfaces: docs/redline/CONTRACT.md, "Car model")."""
import importlib
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "cars")]
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from redline_kit import Mesh, drop_folds, simplify, write_glb  # noqa: E402
import redline_parts as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
ARGS = {a[2:].split("=")[0]: (a.split("=") + ["1"])[1] for a in sys.argv[1:] if a.startswith("--")}
NAMES = [a for a in sys.argv[1:] if not a.startswith("--")]


# The parts surface: a vertex carries the index of its kind in COLOR.g and its hub in COLOR.b. The same list as
# RedlineMaterials.KINDS (src/redline/cars/materials.gd); only ever add at the end.
KINDS = ["trim", "grille", "interior", "plate", "carbon", "chrome", "paint2", "light_head", "light_drl", "light_tail", "tyre", "rim", "disc",
         "caliper", "glass_far"]


def _m(rgb, metal=0.0, rough=0.5, **kw):
    d = {"pbrMetallicRoughness": {"baseColorFactor": [*rgb, kw.pop("a", 1.0)], "metallicFactor": metal, "roughnessFactor": rough}}
    d.update(kw)
    return d


MATERIALS = {
    "parts": _m((0.05, 0.05, 0.05), 0.0, 0.5), "glass_far": _m((0.03, 0.04, 0.05), 0.0, 0.05),
    "paint": _m((0.7, 0.05, 0.04), 0.4, 0.3), "paint2": _m((0.02, 0.02, 0.022), 0.0, 0.25), "carbon": _m((0.02, 0.02, 0.022), 0.0, 0.35),
    "trim": _m((0.02, 0.02, 0.021), 0.0, 0.55), "grille": _m((0.012, 0.012, 0.013), 0.0, 0.6), "chrome": _m((0.8, 0.8, 0.82), 1.0, 0.12),
    "interior": _m((0.03, 0.03, 0.033), 0.0, 0.8), "light_head": _m((0.9, 0.95, 1.0), 0.0, 0.2, emissiveFactor=[0.9, 0.95, 1.0]),
    "light_drl": _m((0.9, 0.95, 1.0), 0.0, 0.2, emissiveFactor=[0.9, 0.95, 1.0]), "light_tail": _m((0.4, 0.01, 0.01), 0.0, 0.2, emissiveFactor=[1.0, 0.03, 0.02]),
    "plate": _m((0.5, 0.5, 0.48), 0.0, 0.5), "tyre": _m((0.02, 0.02, 0.02), 0.0, 0.85), "rim": _m((0.12, 0.12, 0.13), 1.0, 0.3), "disc": _m((0.4, 0.4, 0.41), 1.0, 0.35),
    "caliper": _m((0.7, 0.08, 0.02), 0.0, 0.35), "glass": _m((0.03, 0.04, 0.05), 0.0, 0.03, a=0.7, alphaMode="BLEND"),
}


def bake_ao(targets, others, dist=0.45, samples=128):
    """Ambient occlusion into the vertex colours (rgb), by Cycles. A target shades itself and is shaded by
    `others`; glass doesn't cast. Two passes over the surface take the sampling noise out."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 2
    sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = dist

    def obj(name, v, f):
        me = bpy.data.meshes.new(name)
        me.from_pydata(v.tolist(), [], f.tolist())
        ob = bpy.data.objects.new(name, me)
        sc.collection.objects.link(ob)
        return ob, me
    for i, m in enumerate(others):
        obj(f"b{i}", m.v, m.f[m.mat != "glass"])
    g = 6.0
    obj("ground", np.array([[-g, 0, -g], [g, 0, -g], [g, 0, g], [-g, 0, g]]), np.array([[0, 2, 1], [0, 3, 2]]))
    mat = bpy.data.materials.new("m")
    for m in targets:
        clear = m.mat == "glass"
        solid = None
        for sel in (~clear, clear):  # the solid part first; then the panes, over the solid part
            if not sel.any():
                continue
            used, inv = np.unique(m.f[sel], return_inverse=True)
            ob, me = obj("t", m.v[used], inv.reshape(-1, 3))
            me.normals_split_custom_set_from_vertices(m.n[used].tolist())
            at = me.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
            me.color_attributes.active_color = at
            me.materials.append(mat)
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
            c = np.zeros(len(used) * 4)
            at.data.foreach_get("color", c)
            c = np.clip(c.reshape(-1, 4)[:, :3].mean(1), 0, 1)
            e = np.vstack([me_edges(inv.reshape(-1, 3))])
            for _ in range(2):
                acc, n = c * 2.0, np.full(len(c), 2.0)
                for a, b in ((0, 1), (1, 0)):
                    np.add.at(acc, e[:, a], c[e[:, b]])
                    np.add.at(n, e[:, a], 1.0)
                c = acc / n
            m.col[used, :3] *= (0.10 + 0.90 * c ** 0.8)[:, None]
            if solid is None and not clear[sel].any():
                solid = ob
            else:
                bpy.data.objects.remove(ob)
        if solid is not None:
            bpy.data.objects.remove(solid)


def me_edges(f):
    return np.unique(np.sort(np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0)


def fuse(m, hub=0):
    """Everything but paint and glass becomes the one "parts" surface (its kinds go into the vertices).
    --studio keeps the kinds apart as materials, for tools/blender/studio.py."""
    m.compact()
    if "studio" in ARGS:
        return m
    for i, k in enumerate(KINDS):
        sel = m.mat == k
        if sel.any():
            used = np.unique(m.f[sel])
            m.col[used, 1], m.col[used, 2] = i / 255.0, hub / 255.0
            m.mat[sel] = "parts"
    return m


def trimmed(e):
    """A laid-on piece at its final density; its edge on the centre line stays put (its mirror meets it)."""
    return simplify(e, {"glass": 110}.get(e.mat[0], 260), 0.05, 0.02, lock=np.abs(e.v[:, 0]) < 1e-5)


def build(name, out_dir):
    t0 = time.time()
    car = importlib.import_module(name).CAR()
    cell = float(ARGS.get("cell", 0.0 or (0.013 if "draft" in ARGS else car.cell)))
    half = car.mesh(cell)
    car.label_solid(half)
    extras = car.detail(half) or []  # right-half pieces cut from or laid on the surface
    half.mat[half.mat == "gap"] = "trim"
    covers = [e for e in extras]
    covers = [trimmed(e.compact()) for e in covers]
    whole = Mesh()
    for e in car.parts():  # full-width parts
        whole.add(e)
    cab = P.cabin(car, car.cab, 1900) if car.cab else Mesh()
    fixed = 2 * sum(e.tris() for e in covers) + whole.tris() + cab.tris()
    base = half.copy()
    body = drop_folds(simplify(half, max(3000, (car.tris - fixed) // 2), 0.30, 0.02))
    lod0 = body
    for e in covers:
        lod0.add(e)
    lod0 = lod0.with_mirror().add(whole).add(cab).compact()
    print(f"  body {lod0.tris()} tris (shell {2 * body.tris()}, parts {whole.tris()}, cabin {cab.tris()}, laid on {2 * sum(e.tris() for e in covers)}) {time.time() - t0:.1f}s")
    # wheels and brakes: one mesh, each part tied to its hub; placed where they stand
    gear, gear_far, lod_wheels, placed, hubs = Mesh(), Mesh(), [], [], []
    for i, ax in enumerate("FR"):
        r, w, rr = car.wheel_r[i], car.wheel_w[i], car.rim_r[i]
        wm = wheel_ao(P.rim(rr, w, car.rims[i]).add(P.tyre(r, w, rr)))
        br = P.brake(rr, True, car.disc_r[i], rear=i == 1)
        br.col[:, :3] = 0.55  # brakes sit in the shade of the rim
        wf = simplify(wm.copy(), 1100, 0.10, 0.10)
        star = P.far_wheel(r, w, rr, car.rims[i]["n"])
        for side, (sx, sn) in enumerate(((-1, "L"), (1, "R"))):
            pos, k = (sx * car.wheel_x[i], r, car.axle[i]), 2 * i + side + 1
            hubs += [(f"Wheel_{ax}{sn}", pos), (f"Brake_{ax}{sn}", pos)]

            def put(m):
                return (m.copy() if sx > 0 else m.mirrored()).moved(pos)
            placed += [put(wm), put(br)]
            gear.add(fuse(put(wm), k)).add(fuse(put(br), k + 4))
            gear_far.add(fuse(put(wf), k))
            lod_wheels.append(put(star))
    ups = [(n, e) for n, e in car.upgrades()]
    if "noao" not in ARGS:
        bake_ao([lod0], placed)
        bake_ao([e for _, e in ups], placed + [lod0], samples=64)
        print(f"  ao {time.time() - t0:.1f}s")
    # LOD1: the same shell, coarser, no cabin; LOD2: one paint, one trim, one lamp surface, wheels baked in
    def level(shell_tris, keep, minor):
        s = base.copy()
        s = drop_folds(simplify(s, shell_tris // 2, 0.15, 0.08))
        for e in covers:
            if e.mat[0] in keep:
                s.add(simplify(e.copy(), minor, 0.05, 0.5))
        s = s.with_mirror()
        return s
    lod1 = level(8600, ("light_tail", "light_drl", "light_head", "glass"), 60)
    for e in car.parts():
        if e.tris() and P.extent(e) > 0.35:
            lod1.add(simplify(e.copy(), max(40, e.tris() // 3), 0.1, 0.5))
    lod2 = level(1700, ("light_tail", "light_drl"), 14)
    for m in (lod1, lod2):  # no cabin behind the far panes: they turn solid
        m.mat[m.mat == "glass"] = "glass_far"
        m.compact()
    if "noao" not in ARGS:
        bake_ao([lod1], placed, samples=64)
        bake_ao([lod2], [], samples=64)
    for w in lod_wheels:
        lod2.add(w)
    print(f"  lod1 {lod1.tris()} lod2 {lod2.tris()} {time.time() - t0:.1f}s")
    kinds = ",".join(sorted(set(map(str, lod0.mat))))
    nodes = [{"name": n, "mesh": fuse(m)} for n, m in [("Body", lod0), ("Body_LOD1", lod1), ("Body_LOD2", lod2)] + ups]
    nodes += [{"name": "Wheels", "mesh": gear}, {"name": "Wheels_LOD1", "mesh": gear_far}]
    nodes += [{"name": n, "pos": p} for n, p in hubs + car.points()]
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".glb")
    used = set()
    for n in nodes:
        if n.get("mesh") is not None:
            used |= set(n["mesh"].mat.astype(str))
    mats = {k: dict(v) for k, v in MATERIALS.items() if k in used}
    write_glb(path, nodes, mats)
    print(f"{name}: LOD0 {lod0.tris() + gear.tris()} (wheels {gear.tris()}) LOD1 {lod1.tris() + gear_far.tris()} LOD2 {lod2.tris()} kinds {kinds} "
          f"size {lod0.v.min(0).round(3)} {lod0.v.max(0).round(3)} {os.path.getsize(path) / 1e6:.2f} MB {time.time() - t0:.0f}s", flush=True)


def wheel_ao(m):
    """Wheels turn, so their shading is radial only: dark in the barrel, light on the face (right side, +x)."""
    q = np.hypot(m.v[:, 1], m.v[:, 2])
    face = np.clip((m.v[:, 0] + 0.02) / 0.10, 0.0, 1.0)
    m.col[:, :3] = np.where(q < q.max() * 0.8, 0.12 + 0.88 * face ** 1.5, 1.0)[:, None]
    return m


if __name__ == "__main__":
    for c in NAMES:
        build(c, ARGS.get("out", os.path.join(ROOT, "assets", "models", "redline")))
