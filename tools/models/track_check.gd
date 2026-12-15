extends Node3D
## Review scene (not shipped): a circuit with the camera just before its first tight bend, looking
## down the road (1.0.11 brake marks). Args after --: --track=id --map=theme
func _ready() -> void:
	var track := "dune_sprint"
	var theme := "desert"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--track="):
			track = a.substr(8)
		if a.begins_with("--map="):
			theme = a.substr(6)
	GreyboxArena.force_dressing = true
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/%s.tres" % track)
	t.theme_id = theme
	add_child(t)
	var s0: float = t.tight_bend_starts(RaceTrack.MARK_BEND)[0]
	var at := t.path.pos_at(s0 - 30.0)
	var ahead := t.path.pos_at(s0 - 8.0)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(at + Vector3.UP * 4.0, ahead, Vector3.UP)
	cam.current = true
	if "--props" in OS.get_cmdline_user_args():
		var shadows := t.find_child("ContactShadows", true, false) as MultiMeshInstance3D
		if shadows != null:
			var mm := shadows.multimesh
			var idx := mini(int(OS.get_environment("PROP_IDX")), mm.instance_count - 1)
			var p := shadows.global_transform * mm.get_instance_transform(idx).origin
			cam.look_at_from_position(p + Vector3(5.0, 4.0, 5.0), p, Vector3.UP)
	if "--fireworks" in OS.get_cmdline_user_args():  # 1.0.17: the winner's show, seen from the grid
		var start := t.path.pos_at(-25.0)
		cam.look_at_from_position(start + Vector3.UP * 3.0, t.path.pos_at(0.0) + Vector3.UP * 12.0, Vector3.UP)
		t.celebrate()
