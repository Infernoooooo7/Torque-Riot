"""Studio renders of a REDLINE car .glb in Cycles (shape and reflection check, no game shaders).
Usage: python studio.py car.glb out_prefix [--shots=front,side,rear,...] [--paint=r,g,b] [--mode=paint|clay|zebra]
       [--size=960x540] [--samples=24] [--node=Body]"""
import math
import sys

import bpy
from mathutils import Vector

ARGS = {a[2:].split("=")[0]: (a.split("=") + ["1"])[1] for a in sys.argv[1:] if a.startswith("--")}
POS = [a for a in sys.argv[1:] if not a.startswith("--")]
# name: (camera, target, lens). Blender axes: nose +y, up z.
SHOTS = {
    "front": ((-3.9, 5.6, 1.35), (0, 0.15, 0.5), 52), "cabin": ((-2.6, 2.0, 1.45), (-0.4, 0.0, 0.85), 60), "side": ((-9.5, 0, 0.75), (0, 0, 0.6), 62),
    "rear": ((-3.9, -5.6, 1.55), (0, -0.1, 0.52), 52), "top": ((0, 0.01, 12), (0, 0, 0), 60),
    "nose": ((0, 9.5, 0.8), (0, 0, 0.6), 72), "tail": ((0, -9.5, 0.9), (0, 0, 0.6), 72),
    "high": ((-3.6, 5.0, 3.0), (0, 0.2, 0.45), 50), "lamp": ((-1.9, 4.1, 0.95), (-0.55, 1.7, 0.6), 60),
    "wheel": ((-3.4, 2.4, 0.5), (-0.8, 1.32, 0.38), 60), "rearhigh": ((-3.2, -4.6, 3.0), (0, -0.3, 0.5), 50),
    "wheels": ((3.2, 0.9, 0.75), (0, 0.0, 0.34), 38), "chase": ((0, -6.2, 2.1), (0, 0, 0.6), 40), "tailc": ((-1.7, -4.2, 0.9), (-0.45, -1.9, 0.6), 60),
}


def principled(name, **kw):
    m = bpy.data.materials.get("S_" + name) or bpy.data.materials.new("S_" + name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    for k, v in kw.items():
        b.inputs[k].default_value = v
    return m, b


def ao(m, b, color):
    t = m.node_tree
    a = t.nodes.new("ShaderNodeVertexColor")
    mix = t.nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 0.0
    mix.inputs[1].default_value = color
    t.links.new(a.outputs[0], mix.inputs[2])
    t.links.new(mix.outputs[0], b.inputs["Base Color"])


def main():
    glb, out = POS[0], POS[1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    hide = {"LOD1", "LOD2"} if "node" not in ARGS else set()
    for o in list(bpy.data.objects):
        if any(h in o.name for h in hide) or (o.name.startswith("Up_") and "up" not in ARGS):
            bpy.data.objects.remove(o)
    if "node" in ARGS:
        for o in list(bpy.data.objects):
            if o.type == "MESH" and o.name != ARGS["node"]:
                bpy.data.objects.remove(o)
    pc = tuple(float(c) for c in ARGS.get("paint", "0.85,0.16,0.01").split(",")) + (1,)
    mode = ARGS.get("mode", "paint")
    mats = {
        "paint": dict(**{"Base Color": pc, "Metallic": 0.45, "Roughness": 0.32, "Coat Weight": 1.0, "Coat Roughness": 0.02}),
        "paint2": dict(**{"Base Color": (0.02, 0.02, 0.022, 1), "Roughness": 0.25, "Coat Weight": 1.0, "Coat Roughness": 0.03}),
        "carbon": dict(**{"Base Color": (0.018, 0.018, 0.02, 1), "Roughness": 0.35, "Coat Weight": 0.8, "Coat Roughness": 0.06}),
        "trim": dict(**{"Base Color": (0.012, 0.012, 0.013, 1), "Roughness": 0.45}),
        "grille": dict(**{"Base Color": (0.01, 0.01, 0.011, 1), "Roughness": 0.5}),
        "chrome": dict(**{"Base Color": (0.8, 0.8, 0.82, 1), "Metallic": 1.0, "Roughness": 0.12}),
        "rim": dict(**{"Base Color": (0.09, 0.09, 0.1, 1), "Metallic": 1.0, "Roughness": 0.28}),
        "tyre": dict(**{"Base Color": (0.014, 0.014, 0.014, 1), "Roughness": 0.75}),
        "disc": dict(**{"Base Color": (0.35, 0.35, 0.36, 1), "Metallic": 1.0, "Roughness": 0.35}),
        "caliper": dict(**{"Base Color": (0.7, 0.45, 0.02, 1), "Roughness": 0.3, "Coat Weight": 0.6}),
        "interior": dict(**{"Base Color": (0.035, 0.035, 0.038, 1), "Roughness": 0.7}),
        "light_head": dict(**{"Base Color": (0.8, 0.85, 0.9, 1), "Emission Color": (0.85, 0.93, 1, 1), "Emission Strength": 2.5}),
        "light_drl": dict(**{"Base Color": (0.9, 0.95, 1, 1), "Emission Color": (0.85, 0.94, 1, 1), "Emission Strength": 5.0}),
        "light_tail": dict(**{"Base Color": (0.4, 0.005, 0.003, 1), "Emission Color": (1, 0.02, 0.01, 1), "Emission Strength": 2.2, "Roughness": 0.15}),
        "plate": dict(**{"Base Color": (0.5, 0.5, 0.48, 1), "Roughness": 0.4}),
    }
    made = {}
    for k, v in mats.items():
        if mode == "clay" and k not in ("glass", "tyre", "trim"):
            v = {"Base Color": (0.4, 0.4, 0.41, 1), "Roughness": 0.5}
        made[k] = principled(k, **v)[0]
    g = bpy.data.materials.new("S_glass")  # tinted single sheet: dark transparent + sharp reflection
    g.use_nodes = True
    t = g.node_tree
    t.nodes.clear()
    o = t.nodes.new("ShaderNodeOutputMaterial")
    mx = t.nodes.new("ShaderNodeMixShader")
    tr = t.nodes.new("ShaderNodeBsdfTransparent")
    vc = t.nodes.new("ShaderNodeVertexColor")  # alpha = how clear this pane is
    gl = t.nodes.new("ShaderNodeBsdfGlossy")
    gl.inputs["Roughness"].default_value = 0.01
    ramp = t.nodes.new("ShaderNodeMixRGB")
    ramp.inputs[1].default_value = (0.75, 0.78, 0.8, 1)
    ramp.inputs[2].default_value = (0.18, 0.2, 0.22, 1)
    t.links.new(vc.outputs[1], ramp.inputs[0])
    t.links.new(ramp.outputs[0], tr.inputs[0])
    fr = t.nodes.new("ShaderNodeFresnel")
    fr.inputs[0].default_value = 1.6
    t.links.new(fr.outputs[0], mx.inputs[0])
    t.links.new(tr.outputs[0], mx.inputs[1])
    t.links.new(gl.outputs[0], mx.inputs[2])
    t.links.new(mx.outputs[0], o.inputs[0])
    made["glass"] = g
    if mode == "zebra":
        z = bpy.data.materials.new("S_zebra")
        z.use_nodes = True
        t = z.node_tree
        t.nodes.clear()
        o = t.nodes.new("ShaderNodeOutputMaterial")
        em = t.nodes.new("ShaderNodeEmission")
        tc = t.nodes.new("ShaderNodeTexCoord")
        w = t.nodes.new("ShaderNodeTexWave")
        w.bands_direction = "Z"
        w.inputs["Scale"].default_value = 3.0
        cr = t.nodes.new("ShaderNodeValToRGB")
        cr.color_ramp.elements[0].position = 0.45
        cr.color_ramp.elements[1].position = 0.55
        t.links.new(tc.outputs["Reflection"], w.inputs["Vector"])
        t.links.new(w.outputs["Fac"], cr.inputs[0])
        t.links.new(cr.outputs[0], em.inputs[0])
        t.links.new(em.outputs[0], o.inputs[0])
        made["paint"] = z
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            for s in ob.material_slots:
                k = s.material.name.split(".")[0] if s.material else "trim"
                s.material = made.get(k, made["trim"])
    sc = bpy.context.scene
    # floor + softboxes
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    fl = bpy.context.object
    fl.data.materials.append(principled("floor", **{"Base Color": (0.16, 0.165, 0.175, 1), "Roughness": 0.38})[0])
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = next((n for n in nt.nodes if n.type == "BACKGROUND"), None) or nt.nodes.new("ShaderNodeBackground")
    grad = nt.nodes.new("ShaderNodeTexGradient")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, math.radians(90), 0)
    cr = nt.nodes.new("ShaderNodeValToRGB")
    el = cr.color_ramp.elements
    el[0].position, el[0].color = 0.0, (0.05, 0.055, 0.065, 1)
    el[1].position, el[1].color = 1.0, (0.30, 0.34, 0.42, 1)
    e = el.new(0.5)
    e.color = (0.42, 0.44, 0.48, 1)
    e = el.new(0.62)
    e.color = (0.12, 0.13, 0.16, 1)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ma = nt.nodes.new("ShaderNodeMapRange")
    ma.inputs[1].default_value, ma.inputs[2].default_value = -1, 1
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs[2], ma.inputs[0])
    nt.links.new(ma.outputs[0], cr.inputs[0])
    nt.links.new(cr.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.8

    def area(loc, target, sx, sy, power, col=(1, 1, 1)):
        d = bpy.data.lights.new("A", "AREA")
        d.shape, d.size, d.size_y, d.energy, d.color = "RECTANGLE", sx, sy, power, col
        ob = bpy.data.objects.new("A", d)
        ob.location = loc
        ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)
    area((0, 0, 5.2), (0, 0, 0), 4.2, 9.0, 620)
    area((-6, 2.5, 3.0), (0, 0.3, 0.5), 7.0, 2.4, 380, (1, 0.97, 0.92))
    area((6, -1, 2.6), (0, 0, 0.5), 7.0, 2.2, 300, (0.88, 0.94, 1))
    area((-2, 7.5, 2.4), (0, 0, 0.5), 4.0, 1.0, 180)
    area((-2, -7.5, 2.6), (0, 0, 0.5), 4.0, 1.0, 230)
    size = [int(c) for c in ARGS.get("size", "960x540").split("x")]
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = int(ARGS.get("samples", "20"))
    sc.cycles.use_denoising = True
    sc.cycles.denoiser = "OPENIMAGEDENOISE"
    sc.cycles.max_bounces = 6
    sc.cycles.transparent_max_bounces = 12
    sc.render.threads_mode = "FIXED"
    sc.render.threads = int(ARGS.get("threads", "2"))
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.view_settings.exposure = float(ARGS.get("exposure", "0.0"))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for s in ARGS.get("shots", "front,side,rear").split(","):
        loc, tgt, lens = SHOTS[s]
        cam.location = loc
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.filepath = f"{out}_{s}.png"
        bpy.ops.render.render(write_still=True)


main()
