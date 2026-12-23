extends Node
## Free Ride for the camera: drives at the first ring, through it, and on into the next world, with a
## picture every --every frames from --from m before the ring. Prints how long the swap held the screen.
## xvfb-run … res://tools/redline/ride_shot.tscn -- --track=neon_bay --to=crown_city --dir=builds/shots/ride

var _track := "neon_bay"
var _to := ""
var _dir := "builds/shots/ride"
var _every := 12
var _from := 150.0
var _after := 90
var _clean := false
var _n := 0
var _shots := 0
var _slowest := 0.0
var _last := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=")
		match p[0]:
			"track": _track = p[1]
			"to": _to = p[1]
			"dir": _dir = p[1]
			"every": _every = p[1].to_int()
			"from": _from = p[1].to_float()
			"clean": _clean = true
			"after": _after = p[1].to_int()
	DirAccess.make_dir_recursive_absolute(_dir)
	Prefs.set_value("profile", "practice_mode", Redline.MODE, false)
	var spot: Dictionary = {}
	var t := RedlineTrack.new()
	t.track_def = Redline.track(_track)
	t.path = TrackPath.new(t.track_def)
	t.def3 = t.track_def
	spot = RedlinePortals.places(t, RedlineArcadeGates.places(t, RedlineArcade.by_id(RedlineFreeRide.ID)))[0]
	t.free()
	var look := RedlineProfile.player_look()
	Redline.pending = RedlineArcade.race(RedlineFreeRide.ID, _track, 2, "easy", "clear", look, 3)
	Redline.pending["free_from"] = float(spot["s"]) - _from
	Redline.pending["free_points"] = 12480.0
	Redline.pending["free_speed"] = 50.0
	reparent.call_deferred(get_tree().root)
	await get_tree().process_frame
	get_tree().current_scene = null  # this node outlives the scenes
	get_tree().change_scene_to_file("res://src/main/drive_test.tscn")
	await get_tree().scene_changed
	var ride := _session().mode as RedlineFreeRide
	if not _to.is_empty():
		ride.next_world = _to
		ride.portals.lead_to(Redline.track(_to))
	if _clean:
		_session().hud.visible = false
	_steer(float(spot["lane"]))
	ride._build_in = 0.2
	while _session() == null or _session().arena == null or str(_session().arena.get("track_def").id) == _track:
		await _frame()
	print("RIDE swapped to %s; slowest frame %.0f ms; built ahead %s" % [_session().arena.get("track_def").id, _slowest, (_session().arena as RedlineTrack).build_ms])
	_steer(0.0)
	for i in _after:
		await _frame()
	get_tree().quit()

func _session() -> MatchSession:
	return get_tree().current_scene.get("session") if get_tree().current_scene != null else null

func _frame() -> void:
	await RenderingServer.frame_post_draw
	var now := Time.get_ticks_msec()
	if _last > 0:
		_slowest = maxf(_slowest, now - _last)
	_n += 1
	if _n % _every == 0:
		get_viewport().get_texture().get_image().save_png("%s/%02d.png" % [_dir, _shots])
		_shots += 1
	_last = Time.get_ticks_msec()
	await get_tree().process_frame

func _steer(lane: float) -> void:
	var s := _session()
	s.input_source = func(_tick: int) -> InputFrame:
		var c := s.karts[s.local_kart_id] as RedlineCar
		var path := (s.arena as RedlineTrack).path
		var ahead := path.surface_point(path.dist_of(path.closest(c.get_kart_position())) + 35.0, lane)
		var turn := c.forward_dir().signed_angle_to((ahead - c.get_kart_position()).normalized(), Vector3.UP) * -3.0
		return InputFrame.make(0.6, clampf(turn, -1.0, 1.0))
