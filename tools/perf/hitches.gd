extends Node
## What makes the main thread wait (2.0.1): the time of each sound warm-up step and of opening each screen
## and match. Headless; compare runs on the same machine.
##   $GODOT --headless --path . res://tools/perf/hitches.tscn

const SCENES: Array = [["launch", "res://src/ui/launch.tscn", ""], ["riot home", "res://src/ui/main_menu.tscn", ""], ["redline home", "res://src/redline/ui/hub.tscn", ""],
	["battle", "res://src/main/drive_test.tscn", "scrap_brawl"], ["race", "res://src/main/drive_test.tscn", "race"], ["redline race", "res://src/main/drive_test.tscn", "redline"]]

func _ready() -> void:
	await get_tree().process_frame
	Prefs.set_value("profile", "howto_seen", 9, false)
	for s: Array in SCENES:
		if s[2] != "":
			Prefs.set_value("profile", "practice_mode", s[2], false)
		var t := Time.get_ticks_usec()
		var p := load(s[1]) as PackedScene
		var t1 := Time.get_ticks_usec()
		var n := p.instantiate()
		add_child(n)
		var t2 := Time.get_ticks_usec()
		var worst := 0
		for i in 90:
			var f := Time.get_ticks_usec()
			await get_tree().process_frame
			worst = maxi(worst, Time.get_ticks_usec() - f)
		print("OPEN %-14s load %4d ms, build %4d ms, worst frame after %4d ms" % [s[0], (t1 - t) / 1000, (t2 - t1) / 1000, worst / 1000])
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()
