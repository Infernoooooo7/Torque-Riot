extends Node3D
## Builds every REDLINE world on a thread, --rounds times over, while the main thread draws one and makes
## and frees meshes of its own. Needs a real renderer (xvfb-run). Any engine error is a failure.

const SETTLE := 70

func _ready() -> void:
	var rounds := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rounds="):
			rounds = a.get_slice("=", 1).to_int()
	var cam := Camera3D.new()
	add_child(cam)
	var here: RedlineTrack = null
	for r in rounds:
		for def in RedlineCareer.playable_tracks():
			var t0 := Time.get_ticks_msec()
			RedlineWorldAhead.build(str(def.id))
			var frames := 0
			var slowest := 0
			var times: Array[int] = []
			while not RedlineWorldAhead.ready():
				var f0 := Time.get_ticks_usec()
				await get_tree().process_frame
				times.append(Time.get_ticks_usec() - f0)
			frames = times.size()
			times.sort()
			slowest = times[-1] / 1000
			var ninety := times[int(times.size() * 0.95)] / 1000.0
			var usual := times[times.size() / 2] / 1000.0
			var built := Time.get_ticks_msec() - t0
			var next := RedlineWorldAhead.take(str(def.id))
			if here != null:
				here.queue_free()
			here = next
			add_child(here)
			cam.global_transform = Transform3D(Basis(Vector3.UP, here.path.heading_at(0.0)), here.path.positions[0] + Vector3.UP * 3.0)
			for i in SETTLE:  # its reflections are drawn first, a face per frame
				await get_tree().process_frame
			print("SOAK %d %s: %d ms over %d frames, usual %.1f, 95%% %.1f, slowest %d ms, %d children" % [r, def.id, built, frames, usual, ninety, slowest, here.get_child_count()])
	get_tree().quit()
