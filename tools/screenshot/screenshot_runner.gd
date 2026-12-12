extends Node
## Renders a scene for N physics frames and saves a PNG (needs a real display; in the container
## scripts/screenshot.sh provides Xvfb + software Vulkan). Args after --:
##   --scene=res://... --frames=180 --out=screenshots/name.png [--size=1280x720] [scene args...]

func _ready() -> void:
	var scene_path := "res://src/main/drive_test.tscn"
	var frames := 180
	var out := "screenshots/shot.png"
	var size := Vector2i(1280, 720)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			scene_path = a.substr(8)
		elif a.begins_with("--frames="):
			frames = a.substr(9).to_int()
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--size="):
			var p := a.substr(7).split("x")
			size = Vector2i(p[0].to_int(), p[1].to_int())
	DisplayServer.window_set_size(size)
	get_tree().root.size = size
	add_child(load(scene_path).instantiate())
	for i in frames:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var abs_out := ProjectSettings.globalize_path("res://" + out) if not out.begins_with("/") else out
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var err := img.save_png(abs_out)
	print("SCREENSHOT %s %s (%dx%d)" % ["saved" if err == OK else "FAILED", abs_out, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)
