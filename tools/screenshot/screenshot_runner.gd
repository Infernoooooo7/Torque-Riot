extends Node
## Renders a scene for N physics frames and saves a PNG (needs a real display; in the container
## scripts/screenshot.sh provides Xvfb + software Vulkan). Args after --:
##   --scene=res://... --frames=180 --out=screenshots/name.png [--size=1280x720] [--every=N]
##   [scene args...]   --every: also save name_1.png, name_2.png ... every N frames (play-throughs)
##   --ui-scale=1.4: the Settings UI scale (content scale factor) for small-screen HUD checks
##   --dpi=267: touch controls laid out for a phone of that DPI (e.g. 6.7" 2400x1080 shot at 1600x720)

func _ready() -> void:
	var scene_path := "res://src/main/drive_test.tscn"
	var frames := 180
	var out := "screenshots/shot.png"
	var size := Vector2i(1280, 720)
	var every := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			scene_path = a.substr(8)
		elif a.begins_with("--frames="):
			frames = a.substr(9).to_int()
		elif a == "--start-show":
			StartShow.due = true
			StartShow.follow_sound = false
		elif a.begins_with("--tab="):  # REDLINE hub page
			RedlineHub.open_tab = a.substr(6)
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--every="):
			every = a.substr(8).to_int()
		elif a.begins_with("--dpi="):  # lay touch controls out as on a phone of this DPI (in window pixels)
			TouchControls.dpi_override = a.substr(6).to_float()
		elif a.begins_with("--ui-scale="):
			get_tree().root.content_scale_factor = a.substr(11).to_float()
		elif a.begins_with("--size="):
			var p := a.substr(7).split("x")
			size = Vector2i(p[0].to_int(), p[1].to_int())
	DisplayServer.window_set_size(size)
	get_tree().root.size = size
	add_child(load(scene_path).instantiate())
	var shot := 0
	for i in frames:
		await get_tree().physics_frame
		if every > 0 and i > 0 and i % every == 0:
			shot += 1
			await RenderingServer.frame_post_draw
			var part := get_viewport().get_texture().get_image()
			var p := ProjectSettings.globalize_path("res://" + out.get_basename() + "_%d.png" % shot)
			DirAccess.make_dir_recursive_absolute(p.get_base_dir())
			part.save_png(p)
			print("SCREENSHOT saved %s" % p)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var abs_out := ProjectSettings.globalize_path("res://" + out) if not out.begins_with("/") else out
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var err := img.save_png(abs_out)
	print("SCREENSHOT %s %s (%dx%d)" % ["saved" if err == OK else "FAILED", abs_out, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)
