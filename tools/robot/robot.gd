extends Node
## A robot player (2.2.2): goes through every mode, map, circuit and weather the way a person does, by the
## same screen changes, leaves again after --stay seconds (or right away: --hurry), and prints what is left
## behind each time. Run it with --autodrive after `--` (a bot steers), in a real renderer (xvfb-run) for the
## engine's side and with --headless --fixed-fps 60 for long matches.
##   --set=pages|riot|cups|circuits|redline|arcade|free   --preset=HIGH   --from=N --to=N (part of the list)   --stay=S   --only=<weather>   --rings=N (Free Ride)
##   --times=N (that part, over and over: what still grows then is a leak)
##   --whole   on to the end of each match and its show, or for 4 minutes
##   --steady   the picture keeps its settings, however slow this machine draws
##   --stuck=S   how long a screen may take to open   --deck=<file>   write down every shader met on the way (scripts/build_shader_deck.sh)
##   --trace   in a real renderer, with the engine's --verbose: which line of script made it compile something new

const MATCH := "res://src/main/drive_test.tscn"
const HOME := "res://src/ui/main_menu.tscn"
const STUCK_S := 60.0
const REST_S := 3.0
const WHOLE_S := 240
const SHOW_S := 12.0
const LOOK_EVERY := 0.5  ## s between looks around with --deck
const PAGE_S := 1.0
const TRACE := preload("res://tools/gfx/compile_trace.gd")
const HARVEST := preload("res://tools/gfx/material_harvest.gd")

var plays: Array[Dictionary] = []
var stay: float = 5.0
var weathers: PackedStringArray = RaceMode.WEATHERS
var _worst: int = 0
var _last: int = 0
var _harvest: HARVEST
var _since_look: float = 0.0
var _new: Array[Node] = []  ## with --deck: what appeared since the last frame, some of it for three frames only
var _trace: TRACE

func _arg(key: String, other: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return other

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stay = _arg("stay", "5").to_float()
	if _arg("deck", "") != "":
		_harvest = HARVEST.new()
		GreyboxArena.force_dressing = true  # what is only for the eye too, with --headless
		get_tree().node_added.connect(func(n: Node) -> void: _new.append(n))
	if "--trace" in OS.get_cmdline_user_args():
		_trace = TRACE.new()
		OS.add_logger(_trace)
	if "--steady" in OS.get_cmdline_user_args():
		GraphicsSettings.set_process(false)
	ShaderKeep.begin(get_tree())  # as the launch page does
	if _arg("only", "") != "":
		weathers = [_arg("only", "")]
	if _arg("preset", "") != "":
		GraphicsSettings.preset_name = _arg("preset", "").to_upper()
		GraphicsSettings.apply()
	for what in _arg("set", "riot").split(","):
		_list(what)
	var from := _arg("from", "0").to_int()
	var part := plays.slice(from, _arg("to", str(plays.size())).to_int())
	plays = []
	for i in _arg("times", "1").to_int():
		plays.append_array(part)
	_run.call_deferred()

func _list(what: String) -> void:
	match what:
		"pages":
			for page: String in ["launch", "garage", "profile", "settings", "how_to_play", "credits", "host_join", "lobby"]:
				plays.append({"page": "res://src/ui/%s.tscn" % page})
			for i in Prefs.GARAGE.CARS.count():
				plays.append({"page": HOME, "kart": i})
			for t: Array in RedlineHub.TABS:
				plays.append({"page": RedlineHub.SCENE, "tab": t[0]})
			for c in RedlineCars.cars():
				plays.append({"page": RedlineHub.SCENE, "tab": "garage", "car": str(c.id)})
		"riot":
			var modes := ["scrap_brawl", "last_engine", "beacon_hold", "bolt_rush", "crew_brawl", "tick_tock", "upgrade_ladder"]
			for i in GreyboxArena.MAPS.size():
				plays.append({"mode": modes[i % modes.size()], "map": GreyboxArena.MAPS[i]})
		"cups":
			var cups := ["riot_cup", "star_cup", "frontier_cup", "thunder_cup", "redline_cup"]
			for i in cups.size():
				plays.append({"mode": "race", "cup": cups[i], "weather": weathers[i % weathers.size()]})
		"circuits":  # each one alone: a time trial
			for f in ResourceLoader.list_directory("res://data/tracks"):
				plays.append({"mode": "time_trial", "track": f.get_basename()})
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

## Pictures still in memory with the match gone: whoever holds one keeps its video memory (2.17).
func _held() -> void:
	await get_tree().create_timer(REST_S, true).timeout
	print("RESTED video %.0f MB: textures %.0f, buffers %.0f" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0])
	for dir: String in ["res://assets/textures", "res://assets/models", "res://assets/hdri"]:
		for f in _files(dir):
			if ResourceLoader.has_cached(f):
				print("HELD ", f)

static func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with("/"):
			out.append_array(_files(dir.path_join(f.trim_suffix("/"))))
		elif f.get_extension() in ["jpg", "png", "hdr", "webp"]:
			out.append(dir.path_join(f))
	return out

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
		if p.has("page"):
			await _page(p, what)
			print("PAGED %s | process %d MB | pipelines %s" % [what, RunStats.process_mb(), _pipelines()])
			continue
		var home: String = HOME if not p.has("redline") else RedlineHub.SCENE
		if p.has("redline"):
			Prefs.set_value("profile", "practice_mode", Redline.MODE, false)
			Redline.pending = p["redline"]
		else:
			Prefs.set_value("profile", "practice_mode", p["mode"], false)
			Prefs.set_value("profile", "practice_map", p.get("map", "random"), false)
			Prefs.set_value("profile", "practice_cup", p.get("cup", ""), false)
			Prefs.set_value("profile", "practice_track", p.get("track", ""), false)
			Prefs.set_value("profile", "race_weather", p.get("weather", "clear"), false)
		var t0 := Time.get_ticks_msec()
		await _go(MATCH, what)
		var loaded := Time.get_ticks_msec() - t0
		_worst = 0
		_last = 0
		var frames := Engine.get_process_frames()
		await get_tree().create_timer(stay, true).timeout
		if "--whole" in OS.get_cmdline_user_args():
			await _to_the_end()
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
		print("LEFT %s | in %d ms, %d frames, slowest %d ms, over %s | objects %d nodes %d orphans %d resources %d | memory %.0f MB, video %.0f MB, process %d MB | pipelines %s" % [what,
			loaded, frames, worst, over, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			RunStats.process_mb(), _pipelines()])
		if "--held" in OS.get_cmdline_user_args():
			await _held()
	_look_around()
	print("SOAK DONE %d plays" % plays.size())
	await get_tree().create_timer(REST_S, true).timeout  # quitting within ~10 frames of leaving a race can hang the engine's shutdown
	get_tree().quit()

func _to_the_end() -> void:
	for i in WHOLE_S:
		var s: MatchSession = get_tree().current_scene.get("session") if get_tree().current_scene != null else null
		if s == null or s.mode == null or s.mode.over:
			break
		await get_tree().create_timer(1.0, true).timeout
	await get_tree().create_timer(SHOW_S, true).timeout

## Compiled so far, by what asked for it: a phone builds and keeps every one.
func _pipelines() -> String:
	return " ".join(RunStats.BUILT.keys().map(func(k: String) -> String: return "%s %d" % [k, Performance.get_monitor(RunStats.BUILT[k])]))

## One menu page. Launch opens with its show; the garage pages with the asked car.
func _page(p: Dictionary, what: String) -> void:
	StartShow.due = str(p["page"]) == Screen.LAUNCH
	if p.has("kart"):
		Prefs.set_value("profile", "car", p["kart"], false)
	RedlineHub.open_tab = p.get("tab", RedlineHub.HOME)
	await _go(p["page"], what)
	if p.has("car"):
		for hall: RedlineShowroom in get_tree().root.find_children("*", "RedlineShowroom", true, false):
			hall.set_look({"car": p["car"], "paint": "aa2211", "levels": {}})
	await get_tree().create_timer(PAGE_S if not StartShow.due else stay, true).timeout
	_look_around()

func _look_around() -> void:
	if _harvest == null:
		return
	_harvest.take(get_tree().root)
	_harvest.save(_arg("deck", ""))

func _name(p: Dictionary) -> String:
	if p.has("page"):
		return "PAGE %s %s%s" % [str(p["page"]).get_file(), p.get("tab", ""), p.get("car", p.get("kart", ""))]
	if p.has("redline"):
		var r: Dictionary = p["redline"]
		return "REDLINE %s %s %s %s" % [r.get(RedlineArcade.KEY, "race"), r["track"], r.get("weather", ""), r.get(RedlineTime.KEY, "")]
	return "RIOT %s %s %s" % [p["mode"], p.get("map", p.get("cup", p.get("track", ""))), p.get("weather", "")]

func _go(scene: String, what: String) -> void:
	while Transition.busy:  # a ring of light may have us
		await get_tree().process_frame
	Transition.go(scene)
	await _settled(what)

func _settled(what: String) -> void:
	var until := Time.get_ticks_msec() + int(_arg("stuck", str(STUCK_S)).to_float() * 1000.0)
	while Transition.busy:
		if Time.get_ticks_msec() > until:
			push_error("STUCK: %s" % what)
			get_tree().quit(1)
			return
		await get_tree().process_frame

func _process(delta: float) -> void:
	if _trace != null:
		for found in _trace.take():
			print("COMPILED ", found)
	if _harvest != null:
		var fresh := _new.duplicate()
		_new.clear()
		for n: Variant in fresh:
			if is_instance_valid(n) and (n as Node).is_inside_tree():
				_harvest.node(n)
		_since_look += delta
		if _since_look > LOOK_EVERY:
			_since_look = 0.0
			_look_around()
	var now := Time.get_ticks_msec()
	if _last > 0:
		_worst = maxi(_worst, now - _last)
	_last = now
