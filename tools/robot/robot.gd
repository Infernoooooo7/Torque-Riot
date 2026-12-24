extends Node
## A robot player (2.2.2): goes through every mode, map, circuit and weather the way a person does, by the
## same screen changes, leaves again after --stay seconds (or right away: --hurry), and prints what is left
## behind each time. Run it with --autodrive after `--` (a bot steers), in a real renderer (xvfb-run) for the
## engine's side and with --headless --fixed-fps 60 for long matches.
##   --set=riot|cups|redline|arcade|free   --from=N --to=N (part of the list)   --stay=S   --only=<weather>   --rings=N (Free Ride)

const MATCH := "res://src/main/drive_test.tscn"
const HOME := "res://src/ui/main_menu.tscn"
const STUCK_S := 60.0
const REST_S := 3.0

var plays: Array[Dictionary] = []
var stay: float = 5.0
var weathers: PackedStringArray = RaceMode.WEATHERS
var _worst: int = 0
var _last: int = 0

func _arg(key: String, other: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return other

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stay = _arg("stay", "5").to_float()
	if _arg("only", "") != "":
		weathers = [_arg("only", "")]
	for what in _arg("set", "riot").split(","):
		_list(what)
	var from := _arg("from", "0").to_int()
	plays = plays.slice(from, _arg("to", str(plays.size())).to_int())
	_run.call_deferred()

func _list(what: String) -> void:
	match what:
		"riot":
			var modes := ["scrap_brawl", "last_engine", "beacon_hold", "bolt_rush", "crew_brawl", "tick_tock", "upgrade_ladder"]
			for i in GreyboxArena.MAPS.size():
				plays.append({"mode": modes[i % modes.size()], "map": GreyboxArena.MAPS[i]})
		"cups":
			var cups := ["riot_cup", "star_cup", "frontier_cup", "thunder_cup", "redline_cup"]
			for i in cups.size():
				plays.append({"mode": "race", "cup": cups[i], "weather": weathers[i % weathers.size()]})
		"redline":
			var n := 0
			for t in RedlineCareer.playable_tracks():
				plays.append({"redline": RedlineCareer.quick_race(str(t.id), 1, 5, "normal", weathers[n % weathers.size()], _look(n), n, "busy", str(RedlineTime.ids()[(n + 3) % 4]))})
				n += 1
		"arcade":
			var n := 0
			var tracks := RedlineCareer.playable_tracks()
			for d in RedlineArcade.all():
				if d.id != RedlineFreeRide.ID:
					plays.append({"redline": RedlineArcade.race(d.id, str(tracks[n % tracks.size()].id), maxi(d.rivals_min, 3), "normal", weathers[n % weathers.size()], _look(n), n, str(RedlineTime.ids()[(n + 3) % 4]))})
				n += 1
		"free":
			var n := 0
			for t in RedlineCareer.playable_tracks():
				plays.append({"redline": RedlineArcade.race(RedlineFreeRide.ID, str(t.id), 3, "normal", weathers[n % weathers.size()], _look(n), n, str(RedlineTime.ids()[(n + 3) % 4]))})
				n += 1

func _look(n: int) -> Dictionary:
	var cars := RedlineCars.cars()
	return {"car": str(cars[(n * 5) % cars.size()].id), "paint": "aa2211", "levels": {}}

func _run() -> void:
	get_tree().current_scene = null  # this one outlives every screen
	var n := 0
	for p in plays:
		n += 1
		var what := _name(p)
		print("PLAY %d/%d %s" % [n, plays.size(), what])
		var home: String = HOME if not p.has("redline") else RedlineHub.SCENE
		if p.has("redline"):
			Prefs.set_value("profile", "practice_mode", Redline.MODE, false)
			Redline.pending = p["redline"]
		else:
			Prefs.set_value("profile", "practice_mode", p["mode"], false)
			Prefs.set_value("profile", "practice_map", p.get("map", "random"), false)
			Prefs.set_value("profile", "practice_cup", p.get("cup", ""), false)
			Prefs.set_value("profile", "race_weather", p.get("weather", "clear"), false)
		var t0 := Time.get_ticks_msec()
		await _go(MATCH, what)
		var loaded := Time.get_ticks_msec() - t0
		_worst = 0
		_last = 0
		var frames := Engine.get_process_frames()
		await get_tree().create_timer(stay, true).timeout
		for ring in _arg("rings", "0").to_int():  # Free Ride: on through the rings, ready or not
			var ride := (get_tree().current_scene.get("session") as MatchSession).mode as RedlineFreeRide
			var to := ride.next_world
			var t1 := Time.get_ticks_msec()
			ride._go_through(ride.session.local_kart_id, 60.0)
			await _settled("ring to " + to)
			print("RING %d %s ahead %s | %d ms, memory %.0f MB, video %.0f MB" % [ring + 1, to, RedlineWorldAhead.idle(), Time.get_ticks_msec() - t1,
				Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
			await get_tree().create_timer(stay * (ring % 3), true).timeout
		frames = Engine.get_process_frames() - frames
		var over := false
		var s: MatchSession = get_tree().current_scene.get("session") if get_tree().current_scene != null else null
		if s != null and s.mode != null:
			over = s.mode.over
		var worst := _worst
		await _go(home, what + " (leaving)")
		for i in 10:
			await get_tree().process_frame
		print("LEFT %s | in %d ms, %d frames, slowest %d ms, over %s | objects %d nodes %d orphans %d resources %d | memory %.0f MB, video %.0f MB" % [what,
			loaded, frames, worst, over, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	print("SOAK DONE %d plays" % plays.size())
	await get_tree().create_timer(REST_S, true).timeout  # quitting within ~10 frames of leaving a race can hang the engine's shutdown
	get_tree().quit()

func _name(p: Dictionary) -> String:
	if p.has("redline"):
		var r: Dictionary = p["redline"]
		return "REDLINE %s %s %s %s" % [r.get(RedlineArcade.KEY, "race"), r["track"], r.get("weather", ""), r.get(RedlineTime.KEY, "")]
	return "RIOT %s %s %s" % [p["mode"], p.get("map", p.get("cup", "")), p.get("weather", "")]

func _go(scene: String, what: String) -> void:
	while Transition.busy:  # a ring of light may have us
		await get_tree().process_frame
	Transition.go(scene)
	await _settled(what)

func _settled(what: String) -> void:
	var until := Time.get_ticks_msec() + int(STUCK_S * 1000.0)
	while Transition.busy:
		if Time.get_ticks_msec() > until:
			push_error("STUCK: %s" % what)
			get_tree().quit(1)
			return
		await get_tree().process_frame

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _last > 0:
		_worst = maxi(_worst, now - _last)
	_last = now
