"""Render the tree cards of REDLINE's worlds from CC0 Poly Haven models (fir_tree_01, pine_tree_01,
island_tree_02) with Blender's Cycles: even light, so the picture is albedo with soft occlusion.
Usage: <blender python> tools/redline/render_trees.py <dir with <slug>/<slug>.blend> <tmp dir>
then the same script writes assets/textures/redline/trees.png (needs Pillow in either python)."""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
# name: (blend, object, squeeze sideways, turn, cell x, y, w, h in the 2048 x 1024 atlas)
CARDS = {
    "fir_a": ("fir_tree_01", "fir_tree_01_a_LOD1", 1.0, 0, 0, 0, 512, 1024),
    "fir_b": ("fir_tree_01", "fir_tree_01_b_LOD1", 1.0, 70, 512, 0, 512, 1024),
    "cypress_a": ("fir_tree_01", "fir_tree_01_a_LOD1", 0.42, 40, 1536, 0, 256, 1024),
    "cypress_b": ("fir_tree_01", "fir_tree_01_b_LOD1", 0.44, 160, 1792, 256, 256, 768),
    "olive": ("island_tree_02", "island_tree_02_LOD1", 1.0, 20, 1024, 0, 512, 512),
    "pine": ("pine_tree_01", "pine_tree_01_b_LOD2", 1.0, 0, 1024, 512, 512, 512),
}


def render(src, tmp):
    import bpy
    last = None
    for name, (slug, obj, squeeze, turn, _x, _y, w, h) in CARDS.items():
        if slug != last:
            bpy.ops.wm.open_mainfile(filepath=f"{src}/{slug}/{slug}.blend")
            last = slug
        sc = bpy.context.scene
        for o in bpy.data.objects:
            o.hide_render = o.name != obj
        o = bpy.data.objects[obj]
        o.hide_viewport = False
        for c in bpy.data.collections:
            c.hide_render = False
        o.location = (0, 0, 0)
        o.scale = (squeeze, squeeze, 1)
        o.rotation_mode = "XYZ"
        o.rotation_euler = (0, 0, turn / 57.3)
        bpy.context.view_layer.update()
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
        sc.collection.objects.link(cam)
        cam.data.type = "ORTHO"
        tall = o.dimensions.z
        wide = max(o.dimensions.x, o.dimensions.y) * 1.02
        view_h = max(tall * 1.01, wide * h / w)
        cam.data.ortho_scale = max(view_h, view_h * w / h)
        cam.location = (0, -60, view_h / 2)
        cam.rotation_euler = (1.5708, 0, 0)
        sc.camera = cam
        world = bpy.data.worlds.new("w")
        world.use_nodes = True
        world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
        world.node_tree.nodes["Background"].inputs[1].default_value = 1.15
        sc.world = world
        sc.render.engine = "CYCLES"
        sc.cycles.device = "CPU"
        sc.cycles.samples = 24
        sc.cycles.use_denoising = False
        sc.cycles.max_bounces = 3
        sc.cycles.transparent_max_bounces = 24
        sc.render.film_transparent = True
        sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
        sc.view_settings.view_transform = "Standard"
        sc.render.image_settings.file_format = "PNG"
        sc.render.image_settings.color_mode = "RGBA"
        sc.render.filepath = f"{tmp}/{name}.png"
        bpy.ops.render.render(write_still=True)
        print("CARD", name, "metres high", round(view_h, 2), flush=True)


def pack(tmp):
    from PIL import Image
    atlas = Image.new("RGBA", (2048, 1024))
    for name, (*_n, x, y, _w, _h) in CARDS.items():
        atlas.paste(Image.open(f"{tmp}/{name}.png"), (x, y))
    atlas.save(ROOT / "assets/textures/redline/trees.png")


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] != "pack":
        render(sys.argv[1], sys.argv[2])
    pack(sys.argv[2])
