extends Node3D
## Still views of a RIOT arena without a match, several per run (far quicker than a drive).
## Args after --: --map=neon_bay [--track=riot_ring] [--preset=MEDIUM] [--rain] [--dark] [--out=dir] [--size=1100x500]
##   [--views=0,2]  indices into VIEWS; on a circuit: that many tenths of a lap

const VIEWS: Array = [[Vector3(0, 3.0, 30), Vector3(-14, 2.0, -20)], [Vector3(-30, 3.0, 10), Vector3(40, 4.0, -20)], [Vector3(26, 3.0, -26), Vector3(-40, 2.5, 34)], [Vector3(-10, 3.0, -34), Vector3(8, 3.0, 50)], [Vector3(70, 60, 80), Vector3(0, 0, 0)], [Vector3(-6, 1.7, 14), Vector3(3, 1.6, -4)], [Vector3(-52, 1.7, 30), Vector3(-34, 1.4, 10)]]  # 5, 6: cover seen from a kart
const DRUMS := 6  ## the first group of fuel drums, close

func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var size := str(a.get("size", "1100x500")).split("x")
	DisplayServer.window_set_size(Vector2i(size[0].to_int(), size[1].to_int()))
	GraphicsSettings.set_preset(str(a.get("preset", "MEDIUM")))
	var arena: GreyboxArena
	if a.has("track"):
		var t := RaceTrack.new()
		t.track_def = load("res://data/tracks/%s.tres" % a["track"])
		arena = t
	else:
		arena = load("res://src/arena/greybox_arena.tscn").instantiate()
	arena.theme_id = str(a.get("map", "neon_bay"))
	add_child(arena)
	if a.has("rain"):
		arena.set_rain(true, 0.95)
	if a.has("dark"):
		arena.set_floodlights(false)
	var drums := MeshInstance3D.new()  # as a match would place them
	drums.mesh = CoverKit.fuel_drums()
	drums.position = arena.get_drum_points(FuelDrums.RULES)[0] if not a.has("track") else Vector3.DOWN * 50.0
	add_child(drums)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 4000.0
	add_child(cam)
	cam.make_current()
	for _f in 8:  # the reflection probe takes six frames, one per side
		await get_tree().process_frame
	for v in str(a.get("views", "0,1,2")).split(","):
		var k := v.to_int()
		if a.has("track"):
			var path := (arena as RaceTrack).path
			var s := path.length * k / 10.0
			var i := path.index_at(s)
			cam.position = path.positions[i] + Vector3.UP * 3.0
			cam.look_at(path.pos_at(s + 25.0) + Vector3.UP * 2.0)
		else:
			cam.position = VIEWS[k][0]
			cam.look_at(VIEWS[k][1])
			if k == DRUMS:
				var out := Vector3(drums.position.x, 0, drums.position.z).normalized()
				cam.position = drums.position + Vector3(2.6, 1.5, 3.0)
				cam.look_at(drums.position + Vector3(0, 0.7, 0) - out * 0.4)
		for _f in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var out := "res://%s/%s%s_%d.png" % [a.get("out", "builds/shots/riot21"), a.get("map", "neon_bay"), "_" + str(a["track"]) if a.has("track") else "", k]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out).get_base_dir())
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out))
	OS.kill(OS.get_process_id())  # software Vulkan can hang while it shuts down; the pictures are written
