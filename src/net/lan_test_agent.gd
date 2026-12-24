class_name LanTestAgent
extends Node
## Headless automation role for the multi-process LAN test (scripts/run_lan_test.sh) and the
## `--server` dedicated host. Drives the game only through Net/InputFrames and writes a JSON report.
## Args (after --): --lan-role=host|client --name=N --ip=A --port=P --expect=N --start-after=S
## --duration=S --script=gas|idle|circle|rival --result=path --server --bots=N --set-at=S:key=value

var _matches_started: int = 0
var _rounds: int = 0
const MATCHES_DONE_DELAY_S := 1.5  ## --matches=N: leave this long after the Nth round ends
const DEDICATED_DEFAULTS := {"expect": "2", "start-after": "15", "duration": "0", "timeout": "0", "loop": "1"}
const REMATCH_DELAY_S := 10.0

var role: String = "client"
var opts: Dictionary = {}
var report: Dictionary = {"events": [], "positions": [], "lobby": [], "snap_ticks_by_second": {}}
var _t_start_ms: int = 0
var _match_start_ms: int = -1
var _hosting_ms: int = -1
var _done: bool = false
var _sample_timer: float = 0.0
var _set_done: bool = false
var _over_ms: int = -1
var _stalled_once: bool = false
var _probe: RedlineLanProbe
var _brain: RedlineDriver

static func parse_args(args: PackedStringArray) -> Dictionary:
	var o := {}
	var i := 0
	while i < args.size():
		var a := args[i]
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			o[kv[0]] = kv[1]
		elif a.begins_with("--"):
			# "--key value" form; a bare flag reads as "1".
			if i + 1 < args.size() and not args[i + 1].begins_with("--"):
				o[a.substr(2)] = args[i + 1]
				i += 1
			else:
				o[a.substr(2)] = "1"
		i += 1
	return o

func _ready() -> void:
	opts = parse_args(OS.get_cmdline_user_args())
	if opts.has("server") and not opts.has("lan-role"):
		# Real dedicated host (not a test): wait for 2+ players, start after a 15 s lobby, play full
		# rounds back to back, never quit on its own.
		for k: String in DEDICATED_DEFAULTS:
			if not opts.has(k):
				opts[k] = DEDICATED_DEFAULTS[k]
	role = str(opts.get("lan-role", "host" if opts.has("server") else "client"))
	report["role"] = role
	report["name"] = str(opts.get("name", role))
	Net.local_name = report["name"]
	if opts.has("paint"):  # garage look sent with the player (not saved to this machine's settings)
		Prefs.set_value("profile", "paint", int(opts["paint"]), false)
	if opts.has("car"):
		Prefs.set_value("profile", "car", int(opts["car"]), false)
	if opts.has("redline-car"):  # REDLINE: this player's car, paint and upgrades (scratch save)
		RedlineProfile.use_paths("user://lan_%s.cfg" % report["name"], "user://lan_%s_owner.cfg" % report["name"])
		var id := str(opts["redline-car"])
		var levels := {}
		for path in RedlineUpgrades.RULES.ids:
			levels[path] = int(opts.get("redline-level", "0"))
		var save := RedlineProfile.earned().data
		(save["owned"] as Array).append(id)
		save["selected"] = id
		(save["levels"] as Dictionary)[id] = levels
		(save["paint"] as Dictionary)[id] = str(opts.get("redline-paint", "ffffff"))
	if opts.has("old-view"):  # REDLINE shown the kart modes' way, to compare
		RedlineNetView.TUNING.set("enabled", false)
	_t_start_ms = Time.get_ticks_msec()
	Net.lobby_changed.connect(_on_lobby)
	Net.join_refused.connect(func(r: String) -> void: _event("refused", {"message": r}); _finish())
	Net.host_left.connect(func(r: String) -> void:
		_event("host_left", {"message": r, "state": Net.state}); _finish())
	Net.connection_failed.connect(func(r: String) -> void: _event("connection_failed", {"message": r}); _finish())
	Net.match_started.connect(_on_match_started)
	Net.match_ended.connect(func() -> void: _event("back_in_lobby", {"state": Net.state}))
	var port := int(opts.get("port", NetConstants.GAME_PORT))
	if role == "host":
		Net.settings["bots"] = int(opts.get("bots", 0))
		if opts.has("mode"):
			Net.settings["mode"] = str(opts["mode"])
		if opts.has("weapons"):  # crate pool for this test, e.g. projectile weapons only
			Net.settings["weapons"] = Array(str(opts["weapons"]).split(","))
		if opts.has("map"):
			Net.settings["map"] = str(opts["map"])
		if opts.has("round-time"):
			Net.settings["round_time"] = float(opts["round-time"])
		if opts.has("race-laps"):
			Net.settings["race_laps"] = int(opts["race-laps"])
		if opts.has("race-grace"):
			Net.settings["race_grace"] = float(opts["race-grace"])
		if opts.has("track"):
			Net.settings["track"] = str(opts["track"])
		if opts.has("arcade"):  # one of REDLINE's arcade games
			Net.settings[RedlineArcade.KEY] = str(opts["arcade"])
		if opts.has("traffic"):
			Net.settings[RedlineCivilians.KEY] = str(opts["traffic"])
		if opts.has("difficulty"):
			Net.settings["bot_difficulty"] = str(opts["difficulty"])
		if opts.has("cup"):
			Net.settings["cup"] = str(opts["cup"])
			Net.settings["cup_round"] = 0
			Net.settings["cup_points"] = {}
		Net.settings["seed"] = int(opts.get("seed", "1234"))
		var err := Net.host(port, opts.has("server"))
		_event("hosted", {"error": err, "dedicated": opts.has("server")})
		_hosting_ms = Time.get_ticks_msec()
		if err != OK:
			_finish()
	else:
		var err := Net.join(str(opts.get("ip", "127.0.0.1")), port)
		_event("joining", {"error": err})

func _event(kind: String, data: Dictionary = {}) -> void:
	var e := {"kind": kind, "unix_ms": int(Time.get_unix_time_from_system() * 1000.0),
		"t_ms": Time.get_ticks_msec() - _t_start_ms}
	e.merge(data)
	report["events"].append(e)

func _on_lobby() -> void:
	var names: Array = []
	for p: int in Net.players:
		names.append(str(Net.players[p]["name"]))
	names.sort()
	report["lobby"].append({"t_ms": Time.get_ticks_msec() - _t_start_ms, "players": names,
		"settings": Net.settings.duplicate(), "state": Net.state})
	if role == "client" and not report.has("connected_ms") and Net.state == Net.State.IN_LOBBY:
		report["connected_ms"] = Time.get_ticks_msec() - _t_start_ms
		_event("connected")
		if opts.has("team"):
			Net.set_my_flag("team", int(opts["team"]))
		if opts.has("ready"):
			Net.set_my_flag("ready", true)
	var flags := {}
	for p: int in Net.players:
		flags[str(Net.players[p]["name"])] = {"ready": bool(Net.players[p].get("ready", false)),
			"team": int(Net.players[p].get("team", -1))}
	report["lobby"][-1]["flags"] = flags

func _on_match_started() -> void:
	_matches_started += 1
	_match_start_ms = Time.get_ticks_msec()
	var s := Net.session
	_event("match_started", {"map": s.arena.theme.id if s != null and s.arena != null else "",
		"track": str((s.arena as RaceTrack).track_def.id) if s != null and s.arena is RaceTrack else "",
		"cup_round": int(Net.settings.get("cup_round", -1)), "cup_points": Net.settings.get("cup_points", {})})
	s.kart_spawned.connect(func(id: int) -> void: _event("kart_spawned", {"kart_id": id, "owner": s.owners.get(id, -1),
		"paint": int((s.looks.get(id, {}) as Dictionary).get("paint", -1)),
		"car": int((s.looks.get(id, {}) as Dictionary).get("car", -1)), "name": str(s.names.get(id, "")), "redline": _redline_car(s, id)}))
	s.kart_removed.connect(func(id: int) -> void: _event("kart_removed", {"kart_id": id}))
	s.snapshot_received.connect(_on_snapshot)
	s.event_applied.connect(_on_game_event)
	s.combat.finished_projectile.connect(_on_projectile_drawn_end)
	s.input_source = _scripted_input
	if opts.has("probe") and s.redline():
		_probe = RedlineLanProbe.new()
		add_child(_probe)
		_probe.setup(s, str(opts["probe"]))
	if s.mode is CrewBrawl:
		var teams := {}
		for id: int in (s.mode as CrewBrawl).teams:
			teams[str(s.names.get(id, "?"))] = int((s.mode as CrewBrawl).teams[id])
		_event("teams", {"teams": teams})
	for id: int in s.karts:
		_event("kart_spawned", {"kart_id": id, "owner": s.owners.get(id, -1),
			"paint": int((s.looks.get(id, {}) as Dictionary).get("paint", -1)),
			"car": int((s.looks.get(id, {}) as Dictionary).get("car", -1)), "name": str(s.names.get(id, "")), "redline": _redline_car(s, id)})

## REDLINE: the car as this peer built it (its physics numbers come from these).
func _redline_car(s: MatchSession, id: int) -> Dictionary:
	var c := s.karts.get(id) as RedlineCar
	return {} if c == null else {"look": c.car_look, "rating": c.stats.rating, "top_speed": snappedf(c.stats.top_speed, 0.001)}

func _on_game_event(kind: String, a: Array) -> void:
	match kind:
		"fired":
			_event("fired", {"kart_id": int(a[0]), "weapon": str(a[1])})
		"smash":
			_event("smash", {"victim": int(a[0]), "attacker": int(a[1])})
		"drum_blow", "drum_ready":
			_event("drums", {"what": kind, "group": int(a[0]), "by": int(a[1]) if a.size() > 1 else -1, "standing": Net.session.combat.drums.standing()})
		"race_go":
			_event("race_go", {})
		"race_lap":
			_event("race_lap", {"kart_id": int(a[0]), "laps": int(a[1])})
		"race_finish":
			# 1.0.14: this peer's own race clock when the host's finish arrives (clients ran it at 0:00).
			var clock := (Net.session.mode as RaceMode).race_time if Net.session.mode is RaceMode else -1.0
			_event("race_finish", {"kart_id": int(a[0]), "place": int(a[1]), "finish_time": float(a[2]), "race_time": clock})
		"race_result":
			_event("race_result", {"kart_id": int(a[0]), "result": a[1]})
		"arcade_points":
			_event("arcade_points", {"kart_id": int(a[0]), "points": float(a[1])})
		"arcade_out":
			_event("arcade_out", {"kart_id": int(a[0]), "race_time": (Net.session.mode as RaceMode).race_time})
		"civ_hit":
			_event("civ_hit", {"kart_id": int(a[0]), "car": int(a[1]), "left": (Net.session.mode as RedlineMode).civilians.hits.size()})
		"car_reset":
			_event("car_reset", {"kart_id": int(a[0]), "reason": str(a[1])})
		"score":
			_event("score", {"kart_id": int(a[0]), "score": int(a[1])})
		"round_end":
			var rows: Array = []
			for r: Array in a[0]:
				rows.append([int(r[0]), str(r[1]), int(r[2])])
			# What this peer computes from its own replicated state (must match the host's result).
			var own: Array = []
			for r: Array in Net.session.mode.standings():
				own.append([int(r[0]), str(r[1]), int(r[2])])
			_event("round_end", {"standings": rows, "own_standings": own, "mode": str(Net.settings.get("mode", ""))})
			_rounds += 1
			if opts.has("matches") and _rounds >= int(opts["matches"]):
				get_tree().create_timer(MATCHES_DONE_DELAY_S).timeout.connect(_finish)


## Client: a projectile was removed when the displayed time reached the host's end tick.
func _on_projectile_drawn_end(_pid: int) -> void:
	var e: Dictionary = Net.session.combat.last_proj_end
	if not e.is_empty():
		var hp: Vector3 = e["host_pos"]
		var lp: Vector3 = e["local_pos"]
		_event("proj_end", {"id": int(e["id"]), "kind": int(e["kind"]), "error_m": hp.distance_to(lp)})

func _on_snapshot(_tick: int) -> void:
	var sec := str((Time.get_ticks_msec() - _match_start_ms) / 1000)
	var b: Dictionary = report["snap_ticks_by_second"]
	b[sec] = int(b.get(sec, 0)) + 1

## The local driver's input in the test: still an InputFrame, just scripted.
func _scripted_input(tick: int) -> InputFrame:
	var f := InputFrame.new()
	f.tick = tick
	f.seq = tick
	match str(opts.get("script", "idle")):
		"gas":
			f.throttle = 1.0
		"circle":
			f.throttle = 1.0
			f.steer = 0.6
		"rival":  # REDLINE: drives a whole race by what this screen shows
			var s := Net.session
			if _brain == null or _brain.session != s:
				_brain = RedlineDriver.new(s.arena.get_waypoints())
				_brain.setup_race(s, s.local_kart_id, int(opts.get("rival", "11")))
				_brain.apply_difficulty(BotDifficulty.get_def("hard"))
			if s.karts.has(s.local_kart_id):
				f = _brain.think(s.karts[s.local_kart_id], tick)
				f.tick = tick
				f.seq = tick
		"fire_hold":  # hold Fire the whole time (full-auto check)
			f.fire = true
	if _probe != null:
		_probe.sending(f)
	return f

func _physics_process(delta: float) -> void:
	if _done:
		return
	var now := Time.get_ticks_msec()
	if role == "host" and Net.state == Net.State.HOSTING:
		var start_after := float(opts.get("start-after", "0"))
		var expect := int(opts.get("expect", "1"))
		if _matches_started > 0 and opts.has("lobby-expect"):
			expect = int(opts["lobby-expect"])  # after "Back to lobby": wait for the late joiner
		if opts.has("set-at") and not _set_done:
			var spec := str(opts["set-at"]).split(":", true, 1)
			if (now - _hosting_ms) / 1000.0 >= float(spec[0]):
				var kv := spec[1].split("=")
				Net.set_setting(kv[0], int(kv[1]) if kv[1].is_valid_int() else kv[1])
				_set_done = true
				_event("setting_changed", {"key": kv[0], "value": kv[1]})
		if Net.human_count() >= expect and (now - _hosting_ms) / 1000.0 >= start_after:
			Net.start_match()
	if _match_start_ms >= 0 and opts.has("stall-at") and not _stalled_once:
		# Test hook: freeze this process (like an app switch / GC hitch on a phone).
		var spec := str(opts["stall-at"]).split(":")
		if (now - _match_start_ms) / 1000.0 >= float(spec[0]):
			_stalled_once = true
			_event("stall", {"ms": int(spec[1])})
			OS.delay_msec(int(spec[1]))
	if _match_start_ms >= 0:
		_sample_timer -= delta
		if _sample_timer <= 0.0:
			_sample_timer = 0.5
			_sample_positions()
		var duration := float(opts.get("duration", "10"))
		if duration > 0.0 and (now - _match_start_ms) / 1000.0 >= duration:
			_finish()
		elif opts.has("next-race") and Net.session != null and Net.session.mode.over and _matches_started < int(opts.get("matches", "1")):
			if _over_ms < 0:
				_over_ms = now
			elif (now - _over_ms) / 1000.0 >= REMATCH_DELAY_S:
				_over_ms = -1
				Net.next_match()  # the results screen's Next race
		elif opts.has("loop") and Net.session != null and Net.session.mode.over:
			if _over_ms < 0:
				_over_ms = now
			elif (now - _over_ms) / 1000.0 >= REMATCH_DELAY_S:
				_over_ms = -1
				_match_start_ms = -1
				_hosting_ms = now
				Net.end_match()
	elif float(opts.get("timeout", "60")) > 0.0 and (now - _t_start_ms) / 1000.0 > float(opts.get("timeout", "60")):
		_event("timeout")
		_finish()

func _sample_positions() -> void:
	var s := Net.session
	if s == null:
		return
	var karts := {}
	for id: int in s.karts:
		var p := (s.karts[id] as Kart).get_kart_position()
		karts[str(id)] = {"x": p.x, "y": p.y, "z": p.z, "owner": s.owners.get(id, -1)}
	report["positions"].append({"t_ms": Time.get_ticks_msec() - _match_start_ms, "karts": karts})

func _finish() -> void:
	if _done:
		return
	_done = true
	report["final_state"] = Net.state
	report["last_message"] = Net.last_message
	report["local_kart_id"] = Net.session.local_kart_id if Net.session != null else -1
	report["peer_id"] = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
	if _probe != null:
		report["probe"] = _probe.result()
	var path := str(opts.get("result", ""))
	if not path.is_empty():
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("LAN_AGENT %s done: %d events" % [role, report["events"].size()])
	await get_tree().create_timer(0.3).timeout
	Net.leave("")
	get_tree().quit(0)
