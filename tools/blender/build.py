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
from redline_kit import Mesh, simplify, write_glb  # noqa: E402
import redline_parts as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
ARGS = {a[2:].split("=")[0]: (a.split("=") + ["1"])[1] for a in sys.argv[1:] if a.startswith("--")}
NAMES = [a for a in sys.argv[1:] if not a.startswith("--")]


FAR_TINT = {"carbon": 0.03, "trim": 0.022, "grille": 0.012, "glass": 0.03, "chrome": 0.35, "interior": 0.02, "plate": 0.3, "paint2": 0.03, "light_head": 0.6}


def _m(rgb, metal=0.0, rough=0.5, **kw):
    d = {"pbrMetallicRoughness": {"baseColorFactor": [*rgb, kw.pop("a", 1.0)], "metallicFactor": metal, "roughnessFactor": rough}}
    d.update(kw)
    return d


MATERIALS = {
    "paint": _m((0.7, 0.05, 0.04), 0.4, 0.3), "paint2": _m((0.02, 0.02, 0.022), 0.0, 0.25), "carbon": _m((0.02, 0.02, 0.022), 0.0, 0.35),
    "trim": _m((0.02, 0.02, 0.021), 0.0, 0.55), "grille": _m((0.012, 0.012, 0.013), 0.0, 0.6), "chrome": _m((0.8, 0.8, 0.82), 1.0, 0.12),
    "interior": _m((0.03, 0.03, 0.033), 0.0, 0.8), "light_head": _m((0.9, 0.95, 1.0), 0.0, 0.2, emissiveFactor=[0.9, 0.95, 1.0]),
    "light_drl": _m((0.9, 0.95, 1.0), 0.0, 0.2, emissiveFactor=[0.9, 0.95, 1.0]), "light_tail": _m((0.4, 0.01, 0.01), 0.0, 0.2, emissiveFactor=[1.0, 0.03, 0.02]),
    "plate": _m((0.5, 0.5, 0.48), 0.0, 0.5), "tyre": _m((0.02, 0.02, 0.02), 0.0, 0.85), "rim": _m((0.12, 0.12, 0.13), 1.0, 0.3), "disc": _m((0.4, 0.4, 0.41), 1.0, 0.35),
    "caliper": _m((0.7, 0.08, 0.02), 0.0, 0.35), "glass": _m((0.03, 0.04, 0.05), 0.0, 0.03, a=0.7, alphaMode="BLEND"),
}


def bake_ao(targets, blockers, dist=0.45, samples=48):
    """Ambient occlusion into the vertex colours (rgb), by Cycles. Glass doesn't cast."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 2
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.light_settings.distance = dist

    def obj(name, m, sel=None):
        me = bpy.data.meshes.new(name)
        f = m.f if sel is None else m.f[sel]
        me.from_pydata(m.v.tolist(), [], f.tolist())
        ob = bpy.data.objects.new(name, me)
        sc.collection.objects.link(ob)
        return ob, me
    for i, m in enumerate(blockers):
        obj(f"b{i}", m, m.mat != "glass")
    g = 6.0
    obj("ground", Mesh([[-g, 0, -g], [g, 0, -g], [g, 0, g], [-g, 0, g]], None, [[0, 2, 1], [0, 3, 2]], "trim"))
    for i, m in enumerate(targets):
        ob, me = obj(f"t{i}", m)
        me.normals_split_custom_set_from_vertices(m.n.tolist())
        at = me.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
        me.color_attributes.active_color = at
        mat = bpy.data.materials.new("m")
        me.materials.append(mat)
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        c = np.zeros(len(me.vertices) * 4)
        at.data.foreach_get("color", c)
        c = c.reshape(-1, 4)[:, :3].mean(1)
        c = np.clip(c, 0, 1) ** 0.85
        m.col[:, :3] *= (0.12 + 0.88 * c)[:, None]
        bpy.data.objects.remove(ob)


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
    body = simplify(half, max(3000, (car.tris - fixed) // 2), 0.30, 0.02)
    lod0 = body
    for e in covers:
        lod0.add(e)
    lod0 = lod0.with_mirror().add(whole).add(cab).compact()
    print(f"  body {lod0.tris()} tris (shell {2 * body.tris()}, parts {whole.tris()}, cabin {cab.tris()}, laid on {2 * sum(e.tris() for e in covers)}) {time.time() - t0:.1f}s")
    # wheels
    nodes = []
    wheels, lod_wheels = {}, []
    same = car.wheel_r[0] == car.wheel_r[1] and car.wheel_w[0] == car.wheel_w[1]
    for i, ax in enumerate("FR"):
        r, w, rr = car.wheel_r[i], car.wheel_w[i], car.rim_r[i]
        if i == 1 and same:
            wm = wheels["F"]
        else:
            wm = P.rim(rr, w, car.rims[i]).add(P.tyre(r, w, rr))
        wheels[ax] = wm
        br = P.brake(rr, True, car.disc_r[i], rear=i == 1)
        for sx, sn in ((-1, "L"), (1, "R")):
            pos = (sx * car.wheel_x[i], r, car.axle[i])
            nodes.append({"name": f"Wheel_{ax}{sn}", "mesh": wm if sx > 0 else wm.mirrored(), "pos": pos})
            nodes.append({"name": f"Brake_{ax}{sn}", "mesh": br if sx > 0 else br.mirrored(), "pos": pos})
            far = P.far_wheel(r, w, rr, car.rims[i]["n"])
            lod_wheels.append((far if sx > 0 else far.mirrored()).moved(pos))
    ups = [(n, e) for n, e in car.upgrades()]
    placed = [n["mesh"].moved(n["pos"]) for n in nodes]
    if "noao" not in ARGS:
        bake_ao([lod0] + [e for _, e in ups], [lod0] + placed)
        car_wheel_ao(nodes)
        print(f"  ao {time.time() - t0:.1f}s")
    # LOD1: the same shell, coarser, no cabin; LOD2: one paint, one trim, one lamp surface, wheels baked in
    def level(shell_tris, keep, minor):
        s = base.copy()
        s = simplify(s, shell_tris // 2, 0.15, 0.08)
        for e in covers:
            if e.mat[0] in keep:
                s.add(simplify(e.copy(), minor, 0.05, 0.5))
        s = s.with_mirror()
        return s
    lod1 = level(8600, ("light_tail", "light_drl", "light_head", "glass"), 60)
    for e in car.parts():
        if e.tris() and P.extent(e) > 0.35:
            lod1.add(simplify(e.copy(), max(40, e.tris() // 3), 0.1, 0.5))
    lod1.mat[np.isin(lod1.mat, ("carbon", "grille", "interior", "plate", "chrome", "paint2"))] = "trim"
    lod1.mat[np.isin(lod1.mat, ("light_drl",))] = "light_head"
    lod1.compact()
    lod2 = level(1700, ("light_tail", "light_drl"), 14)
    for k, c in FAR_TINT.items():  # LOD2's trim surface carries its colours in the vertices
        lod2.col[np.unique(lod2.f[lod2.mat == k]), :3] = c
    lod2.mat[np.isin(lod2.mat, ("carbon", "grille", "interior", "plate", "chrome", "paint2", "glass", "light_head"))] = "trim"
    lod2.mat[lod2.mat == "light_drl"] = "light_tail"
    for w in lod_wheels:
        q = w.copy()
        q.mat[:] = "trim"
        lod2.add(q)
    lod2.compact()
    if "noao" not in ARGS:
        bake_ao([lod1, lod2], [lod1] + placed, samples=24)
    print(f"  lod1 {lod1.tris()} lod2 {lod2.tris()} {time.time() - t0:.1f}s")
    nodes = [{"name": "Body", "mesh": lod0}, {"name": "Body_LOD1", "mesh": lod1}, {"name": "Body_LOD2", "mesh": lod2}] + nodes
    nodes += [{"name": n, "mesh": e.compact()} for n, e in ups]
    nodes += [{"name": n, "pos": p} for n, p in car.points()]
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".glb")
    used = set()
    for n in nodes:
        if n.get("mesh") is not None:
            used |= set(n["mesh"].mat.astype(str))
    write_glb(path, nodes, {k: v for k, v in MATERIALS.items() if k in used})
    tw = sum(n["mesh"].tris() for n in nodes if n["name"][:5] in ("Wheel", "Brake"))
    print(f"{name}: LOD0 {lod0.tris() + tw} (wheels {tw}) surfaces {','.join(sorted(set(map(str, lod0.mat))))} size {lod0.v.min(0).round(3)} {lod0.v.max(0).round(3)} "
          f"{os.path.getsize(path) / 1e6:.2f} MB {time.time() - t0:.0f}s", flush=True)


def car_wheel_ao(nodes):
    """Wheels turn, so their shading is radial only: dark in the barrel, light on the face."""
    for n in nodes:
        m = n["mesh"]
        if n["name"].startswith("Wheel"):
            out = np.abs(m.v[:, 0]) * np.sign(m.v[:, 0]) * (1 if n["name"].endswith("R") else -1)
            q = np.hypot(m.v[:, 1], m.v[:, 2])
            face = np.clip((out + 0.02) / 0.10, 0.0, 1.0)
            rimv = q < q.max() * 0.8
            m.col[:, :3] = np.where(rimv, 0.25 + 0.75 * face, 1.0)[:, None]


if __name__ == "__main__":
    for c in NAMES:
        build(c, ARGS.get("out", os.path.join(ROOT, "assets", "models", "redline")))
