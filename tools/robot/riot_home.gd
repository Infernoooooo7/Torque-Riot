extends Node
## Goes in and out of the two games' homes by the same taps a person makes, at any moment and with any
## saved look (2.13.1: "crashing as soon as I click on RIOT"). Real renderer:
##   xvfb-run … res://tools/robot/riot_home.tscn -- --rounds=N --seed=N

const LAUNCH := "res://src/ui/launch.tscn"

func _arg(key: String, other: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1).to_int()
	return other

func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	if get_meta("on", false):
		return
	set_meta("on", true)
	_run.call_deferred()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _arg("seed", 1)
	var tree := get_tree()
	var presets := GraphicsSettings.available_presets(false)
	for i in _arg("rounds", 40):
		StartShow.due = i % 4 == 0
		GraphicsSettings.set_preset(presets[rng.randi_range(0, presets.size() - 1)])
		for key: String in ["paint", "decal", "horn", "car", "finish", "rim", "caliper"]:
			Prefs.set_value("profile", key, rng.randi_range(0, 60))
		tree.change_scene_to_file(LAUNCH)
		await _wait(rng.randi_range(2, 25))
		var riot := i % 3 != 2
		var half: Button = tree.current_scene.find_child("Riot" if riot else "Redline", true, false)
		half.pressed.emit()
		await _wait(2)
		while Transition.busy:
			await tree.process_frame
		await _wait(rng.randi_range(0, 25))
		print("ROUND %d %s %s, car %d, %d MB, %d nodes" % [i, tree.current_scene.name, GraphicsSettings.preset_name,
			int(Prefs.get_value("profile", "car")), OS.get_static_memory_usage() / 1048576, tree.get_node_count()])
	print("ROUNDS DONE")
	tree.quit()
