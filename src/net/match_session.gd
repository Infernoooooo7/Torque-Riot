class_name MatchSession
extends Node3D
## One networked match. Host: simulates every kart at 60 Hz from validated InputFrames and sends
## 30 Hz WorldSnapshots. Client: sends its InputFrame every tick and renders all karts (its own
## included: pure host authority in M2) from interpolated snapshots (SPEC §10).

signal kart_spawned(kart_id: int)
signal kart_removed(kart_id: int)
signal snapshot_received(tick: int)
signal event_applied(kind: String, args: Array)

const ARENA_SCENE := preload("res://src/arena/greybox_arena.tscn")
const KART_SCENE := preload("res://src/kart/kart.tscn")
const BOT_OWNER := 0
const MODE_DEFS := {"scrap_brawl": preload("res://data/modes/scrap_brawl.tres"),
	"crew_brawl": preload("res://data/modes/crew_brawl.tres"),
	"beacon_hold": preload("res://data/modes/beacon_hold.tres"),
	"bolt_rush": preload("res://data/modes/bolt_rush.tres"),
	"last_engine": preload("res://data/modes/last_engine.tres"),
	"upgrade_ladder": preload("res://data/modes/upgrade_ladder.tres"),
	"tick_tock": preload("res://data/modes/tick_tock.tres"),
	"race": preload("res://data/modes/race.tres"),
	"redline": preload("res://data/modes/redline.tres")}
const MODE_SCRIPTS := {"scrap_brawl": preload("res://src/modes/scrap_brawl.gd"),
	"crew_brawl": preload("res://src/modes/crew_brawl.gd"),
	"beacon_hold": preload("res://src/modes/beacon_hold.gd"),
	"bolt_rush": preload("res://src/modes/bolt_rush.gd"),
	"last_engine": preload("res://src/modes/last_engine.gd"),
	"upgrade_ladder": preload("res://src/modes/upgrade_ladder.gd"),
	"tick_tock": preload("res://src/modes/tick_tock.gd"),
	"race": preload("res://src/modes/race.gd"),
	"redline": preload("res://src/redline/redline_mode.gd")}
const CLOCK_SMOOTHING := 0.1
const CLOCK_SNAP_MS := 250.0

var muted: bool = false  ## a replay runs: what the cars do is not news
var is_host: bool = false
var arena: GreyboxArena
var tick: int = 0
var karts: Dictionary = {}  ## kart_id -> Kart
var owners: Dictionary = {}  ## kart_id -> peer id (0 = bot)
var names: Dictionary = {}  ## kart_id -> String
var looks: Dictionary = {}  ## kart_id -> garage look {"paint", "decal", "horn"}
var local_kart_id: int = -1
static var force_audio: bool = false
var _autopilots: Dictionary = {}  ## kart_id -> BotDriver steering a finished player's car (1.0.22)  ## tests: build engine sounds even headless (servers skip them)
## Where the local driver's input comes from (default: touch/keyboard/gamepad). Tests and the LAN
## harness replace it; it still produces InputFrames.
var input_source: Callable
var combat: CombatSystem
var mode: BaseMode
var settings: Dictionary = {}
var _scripted: Dictionary = {}  ## kart_id -> InputFrame for idle "bots" driven by tests

var _local_input: LocalInput
var _bots: Dictionary = {}  ## kart_id -> BotDriver
var _inputs: Dictionary = {}  ## kart_id -> {"frame": InputFrame, "tick": int}
var _last_seq: Dictionary = {}  ## kart_id -> int
var _interps: Dictionary = {}  ## kart_id -> SnapshotInterpolator
var net_view: RedlineNetView  ## REDLINE clients: every car at one moment, our own predicted (null elsewhere)
var _receiver := SnapshotReceiver.new()
var _clock_offset_ms: float = 0.0
var _clock_synced: bool = false
var _camera: KartCamera
var hud: Hud
var shifts: HarborShifts
var juice: Juice  ## kart battle's effects (null in REDLINE)
var redline_fx: RedlineFx  ## REDLINE's effects (null elsewhere)
var _last_heard_ms: Dictionary = {}  ## host: peer -> msec of last input
var _last_snapshot_ms: int = 0  ## client
var _last_process_ms: int = 0  ## wall time of the last idle frame (network polls happen there)
var _fire_held: int = 0  ## ticks the current Fire press has lasted (client)
var _fire_latch: int = 0
var _latched_rear: bool = false

## `players`: peer id -> {"name"} (defaults to the lobby; practice passes its own).
func setup(as_host: bool, p_settings: Dictionary, players: Dictionary = {}) -> void:
	Audio.menu_music(false)  # the match has its own music
	is_host = as_host
	settings = p_settings
	if redline():
		arena = Redline.make_arena(settings)
	elif str(settings.get("mode", "")) == "race":  # a circuit instead of the brawl yard (0.12.0)
		var track := RaceTrack.new()
		var track_id := str(settings.get("track", RaceMode.DEFAULT_TRACK))
		var cup := RaceMode.load_cup(settings)
		if cup != null:  # a Cup race: its circuit on its venue (0.12.1)
			var round_i := RaceMode.cup_round(settings)
			track_id = cup.tracks[round_i]
			settings = settings.duplicate()
			settings["map"] = cup.maps[round_i]
		track.track_def = load("res://data/tracks/%s.tres" % track_id)
		arena = track
	else:
		arena = ARENA_SCENE.instantiate()
	arena.theme_id = GreyboxArena.resolve_map(str(settings.get("map", "harbor")), int(settings.get("seed", 12345)))
	add_child(arena)
	_local_input = LocalInput.new()
	add_child(_local_input)
	input_source = _local_input.sample
	var mode_id := str(settings.get("mode", "scrap_brawl"))
	if not MODE_DEFS.has(mode_id):
		mode_id = "scrap_brawl"
	var mdef: ModeDef = (MODE_DEFS[mode_id] as ModeDef).duplicate()
	if bool(settings.get("glass_hull", false)):
		mdef.hull_plates = 1
	# Scrap Pistol: a lobby option (on by default in Practice and new lobbies); never in modes
	# that switch it off (Tick Tock).
	mdef.sidearm = mdef.sidearm and bool(settings.get("sidearm", false))
	mdef.aim_assist = mdef.aim_assist and bool(settings.get("aim_assist", false))
	mdef.drums = mdef.drums and bool(settings.get("drums", false))
	# Wreck Echo: absent = on (M4 behaviour); new lobbies and Practice switch it off (owner: a
	# smashed car you can still drive looked like a bug).
	mdef.wreck_echo = mdef.wreck_echo and bool(settings.get("wreck_echo", true))
	if redline():  # 2.0: pure racing, nobody is armed
		mdef.crates = false
		mdef.sidearm = false
		mdef.aim_assist = false
		mdef.wreck_echo = false
	if settings.has("round_time") and mode_id != "race" and mode_id != Redline.MODE:  # a race runs until the flag
		mdef.round_time = float(settings["round_time"])
	if bool(settings.get("time_trial", false)):  # Time Trial (0.13.0): alone, no weapons
		mdef.crates = false
		mdef.sidearm = false
	if settings.has("race_grace"):  # LAN tests: a short wait after the winner
		mdef.race_finish_grace = float(settings["race_grace"])
	if settings.has("race_laps"):
		mdef.race_laps = maxi(1, int(settings["race_laps"]))
	var limits: Dictionary = settings.get("score_limits", {})
	if limits.has(mode_id):
		mdef.score_limit = int(limits[mode_id])  # per mode; 0 = no limit
	elif settings.has("score_limit"):
		mdef.score_limit = int(settings["score_limit"])
	mode = Redline.make_mode(settings) if redline() else (MODE_SCRIPTS[mode_id] as GDScript).new()
	mode.name = "Mode"
	add_child(mode)
	mode.setup(self, mdef, int(settings.get("lives", 0)))
	combat = CombatSystem.new()
	combat.name = "Combat"
	add_child(combat)
	var pool: Variant = settings.get("weapons", null)
	if not mdef.crate_pool.is_empty() and mdef.crates:
		pool = mdef.crate_pool  # Race: crates drop guns by rarity (0.12.2)
	combat.setup(self, mdef, is_host, int(settings.get("seed", 12345)), pool)
	combat.add_crate_points(arena.get_crate_points())
	shifts = HarborShifts.new()
	shifts.name = "HarborShifts"
	add_child(shifts)
	var kinds: Array = []
	for k in settings.get("shifts", HarborShifts.KINDS):  # only the shifts that suit this map
		if arena.theme.shifts.has(str(k)):
			kinds.append(k)
	shifts.setup(self, kinds, float(settings.get("shift_interval", 0.0)))
	if redline():
		shifts.enabled = PackedStringArray()
		if RaceMode.weather_of(settings) != "changing":
			shifts.set_weather(RaceMode.weather_of(settings))
	if mode_id == "race" and RaceMode.weather_of(settings) != "changing":  # 1.0.6: one weather all race
		shifts.enabled = PackedStringArray()
		shifts.set_weather(RaceMode.weather_of(settings))
	if is_host:
		_host_spawn_all(settings, players if not players.is_empty() else Net.players)
	elif redline() and RedlineNetView.on():
		net_view = RedlineNetView.new(self)

## REDLINE (2.0): full-size cars, their own track, driver, camera, HUD and effects (src/redline/).
func redline() -> bool:
	return str(settings.get("mode", "")) == Redline.MODE

# ---------------------------------------------------------------- host

func _host_spawn_all(p_settings: Dictionary, players: Dictionary) -> void:
	var peers: Array = players.keys()
	peers.sort()
	var spawns := arena.get_spawn_points()
	var kart_id := 0
	if redline():  # 2.0: rivals matched to the players' cars; Equal cars
		settings = settings.duplicate()  # not the lobby's copy: the next match picks new rivals
		settings["redline_field"] = RedlineField.for_host(settings, peers.map(func(p: int) -> Dictionary:
			return Prefs.GARAGE.sanitize(players[p].get("look", {})).get(RedlineCars.LOOK_KEY, {})))
	for peer: int in peers:
		if kart_id >= NetConstants.MAX_KARTS:
			break
		_host_spawn(kart_id, peer, str(players[peer]["name"]), spawns[kart_id % spawns.size()],
			arena.spawn_heading(kart_id % spawns.size()),
			RedlineField.race_look(settings, Prefs.GARAGE.sanitize(players[peer].get("look", {}))))
		kart_id += 1
	var bots := clampi(int(p_settings.get("bots", 0)), 0, NetConstants.MAX_KARTS - kart_id)
	var rivals := RivalRoster.get_roster()
	var field := rivals.pick(bots, int(p_settings.get("seed", 0)))  # 1.0.16: named rivals in their own cars
	var racers := Redline.pick_rivals(self, bots) if redline() else ([] as Array[Dictionary])
	for i in bots:
		if redline():
			var l: Dictionary = Prefs.GARAGE.sanitize({RedlineCars.LOOK_KEY: racers[i]["look"]})
			l["rival"] = racers[i]["rival"]  # who drives (host only)
			_host_spawn(kart_id, BOT_OWNER, str(racers[i]["name"]), spawns[kart_id % spawns.size()],
				arena.spawn_heading(kart_id % spawns.size()), l)
			_bots[kart_id] = _make_bot(kart_id, 0)
			kart_id += 1
			continue
		_host_spawn(kart_id, BOT_OWNER, rivals.names[field[i]], spawns[kart_id % spawns.size()],
			arena.spawn_heading(kart_id % spawns.size()), rivals.look(field[i]))
		_bots[kart_id] = _make_bot(kart_id, 0 if arena is RaceTrack else 4 + i)  # racers start at the line
		kart_id += 1

## Whether a bot times its race start (1.0.21): Hard bots do.
func bot_rockets(kart_id: int) -> bool:
	var b: BotDriver = _bots.get(kart_id)
	return b != null and b.rocket_starts

func _make_bot(kart_id: int, start_index: int) -> BotDriver:
	var b := Redline.make_driver(self, kart_id, start_index) if redline() else BotDriver.new(arena.get_waypoints(), start_index)
	b.combat = combat
	b.kart_id = kart_id
	b.apply_difficulty(BotDifficulty.get_def(str(settings.get("bot_difficulty", "normal"))))
	if settings.has("bot_level"):  # tests and benchmarks pin the brain directly
		b.level = int(settings["bot_level"])
	if arena.has_method("layout_scale"):
		b.reach_scale = arena.layout_scale()
	return b

func _host_spawn(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3, heading: float = PI,
		look: Dictionary = {}) -> void:
	if look.is_empty():
		look = Prefs.GARAGE.bot_look(kart_id)
	_spawn_local(kart_id, owner_peer, kart_name, pos, heading, false, look)
	Net.broadcast_spawn(kart_id, owner_peer, kart_name, pos, heading, look)

## Camera follow target, HUD and juice for a player-facing match (not for headless hosts/tests).
func create_presentation(with_touch: bool) -> Hud:
	hud = RedlineHud.new() if redline() else Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(self, with_touch)
	Audio.match_music(settings)
	BlackBox.watch(self)
	if hud.touch != null:
		_local_input.touch = hud.touch
	if redline():
		redline_fx = RedlineFx.new()
		redline_fx.name = "RedlineFx"
		add_child(redline_fx)
		redline_fx.setup(self, _camera)
		var replay := RedlineReplay.new()
		add_child(replay)
		replay.setup(self)
		(hud as RedlineHud).replay = replay
	else:
		juice = Juice.new()
		juice.name = "Juice"
		add_child(juice)
		juice.setup(self, _camera)
	var overlay := DebugOverlay.new()
	overlay.name = "DebugOverlay"
	add_child(overlay)
	_warm_up.call_deferred()
	return hud

## Everything the match may show later is drawn once, unseen, while it opens.
func _warm_up() -> void:
	if is_inside_tree() and GreyboxArena.wants_dressing():
		WarmUp.run(self, get_viewport().get_camera_3d(), [] as Array[GeometryInstance3D] if redline() else FxLooks.samples())

## Host: add a kart at a given spot (practice extras, tests). owner 0 = bot driven by `driver`
## (null = idle). Returns the kart id.
func host_add_kart(owner_peer: int, kart_name: String, pos: Vector3, heading: float, driver: BotDriver = null) -> int:
	var kart_id := 0
	while karts.has(kart_id):
		kart_id += 1
	_host_spawn(kart_id, owner_peer, kart_name, pos, heading)
	if owner_peer == BOT_OWNER:
		_bots[kart_id] = driver
	return kart_id

## Validate and store a client's InputFrame (SPEC §10: sender check + clamping).
## Returns false when rejected.
## `match_id` (the match's seed, -1 = unchecked) rejects frames sent by a client's previous match.
func host_receive_input(sender: int, kart_id: int, raw: Array, match_id: int = -1) -> bool:
	if not owners.has(kart_id) or owners[kart_id] != sender:
		return false
	if match_id != -1 and match_id != int(settings.get("seed", match_id)):
		return false
	var frame := InputFrame.from_array(raw).clamped()
	if frame.seq <= int(_last_seq.get(kart_id, 0)):
		return false
	_last_seq[kart_id] = frame.seq
	_inputs[kart_id] = {"frame": frame, "tick": tick}
	_last_heard_ms[sender] = Time.get_ticks_msec()
	return true

## Host: drive a script-controlled kart (owner 0 without a BotDriver) with this frame from now on.
func host_set_frame(kart_id: int, frame: InputFrame) -> void:
	_scripted[kart_id] = frame

## Latest accepted input for a kart (host), or null.
func host_input_for(kart_id: int) -> InputFrame:
	var entry: Dictionary = _inputs.get(kart_id, {})
	return entry.get("frame") as InputFrame if not entry.is_empty() else null

func on_peer_left(peer: int) -> void:
	for kart_id: int in owners.keys():
		if owners[kart_id] != peer:
			continue
		if bool(Net.settings.get("bot_takeover", false)):
			emit_event("owner_changed", [kart_id, BOT_OWNER])
			_bots[kart_id] = _make_bot(kart_id, kart_id)
		else:
			_remove_kart(kart_id)
			Net.broadcast_despawn(kart_id)

func _host_tick() -> void:
	_drop_silent_peers()
	var frames := {}
	for kart_id: int in karts:
		var kart: Kart = karts[kart_id]
		var owner_peer: int = owners[kart_id]
		var frame: InputFrame
		if owner_peer == BOT_OWNER:
			var bot: BotDriver = _bots.get(kart_id)
			frame = bot.think(kart, tick) if bot != null else _scripted.get(kart_id, InputFrame.new())
		elif owner_peer == multiplayer.get_unique_id():
			frame = input_source.call(tick)
			_last_seq[kart_id] = frame.seq
		else:
			var entry: Dictionary = _inputs.get(kart_id, {})
			if entry.is_empty() or tick - int(entry["tick"]) > NetConstants.INPUT_TIMEOUT_TICKS:
				frame = InputFrame.new()
			else:
				frame = entry["frame"]
		if mode.autopilot(kart_id):  # 1.0.22: the victory lap drives itself, guns quiet
			if not _autopilots.has(kart_id):
				_autopilots[kart_id] = _make_bot(kart_id, 0)
			frame = (_autopilots[kart_id] as BotDriver).think(kart, tick)
			frame.fire = false
			frame.rear_modifier = false
		if kart.disabled or mode.over or mode.input_locked(kart_id):
			if owner_peer != BOT_OWNER and not kart.disabled:
				mode.observe_held_input(kart_id, frame)  # 1.0.21: timing the start
				kart.grid_throttle = maxf(0.0, frame.throttle)  # the engine revs on the grid
			frame = InputFrame.new()
		else:
			kart.grid_throttle = 0.0
		kart.set_input(frame)
		frames[kart_id] = frame
	var dt := 1.0 / NetConstants.TICK_RATE
	mode.host_track(dt)
	combat.host_tick(frames, tick, dt)
	shifts.host_tick(dt)
	mode.host_tick(dt)
	combat.update_visuals(float(tick))
	if tick % NetConstants.SNAPSHOT_EVERY_TICKS == 0:
		Net.broadcast_snapshot(build_snapshot().encode())

func _process(_delta: float) -> void:
	_last_process_ms = Time.get_ticks_msec()

## True while catching up after a stall: packets that arrived meanwhile haven't been polled yet,
## so silence can't be judged (a hitch on the host must not drop every client).
func _stalled() -> bool:
	return _last_process_ms != 0 and Time.get_ticks_msec() - _last_process_ms > NetConstants.HITCH_MS

func _drop_silent_peers() -> void:
	var now := Time.get_ticks_msec()
	if _stalled():
		for p: int in _last_heard_ms:
			_last_heard_ms[p] = now
		return
	for kart_id: int in owners.keys():
		var peer: int = owners.get(kart_id, BOT_OWNER)
		if peer == BOT_OWNER or peer == multiplayer.get_unique_id():
			continue
		if not _last_heard_ms.has(peer):
			# Grace from spawn: a phone may take a few seconds to load before its first input.
			_last_heard_ms[peer] = now + NetConstants.JOIN_GRACE_MS - NetConstants.PEER_SILENT_DROP_MS
		elif now - int(_last_heard_ms[peer]) > NetConstants.PEER_SILENT_DROP_MS:
			_last_heard_ms.erase(peer)
			Net.drop_peer(peer)

## Host: apply a discrete event locally and replicate it reliably to every client (SPEC §10).
func emit_event(kind: String, args: Array) -> void:
	if muted:
		return
	if not is_host:
		return
	on_event(kind, args)
	Net.broadcast_event(kind, args)

## Apply an event (host: from emit_event; clients: from Net._event).
func on_event(kind: String, args: Array) -> void:
	var revenge := false
	if kind == "smash" and is_host:
		var attacker_hull := combat.hull(int(args[1]))
		revenge = attacker_hull != null and attacker_hull.last_smashed_by == int(args[0])
		if revenge:
			attacker_hull.last_smashed_by = -1  # one revenge per grudge
	if kind == "owner_changed" and owners.has(int(args[0])):
		owners[int(args[0])] = int(args[1])
	combat.apply_event(kind, args)
	mode.apply_event(kind, args)
	shifts.apply_event(kind, args)
	if kind == "round_end":
		combat.round_over = true  # nothing in flight may hit or score after the whistle
	if kind == "eliminated" and int(args[0]) == local_kart_id and _camera != null:
		for id: int in karts:
			if id != local_kart_id and not (karts[id] as Kart).disabled:
				_camera.follow(karts[id])  # out of lives: spectate someone still racing
				break
	if kind == "smash" and is_host:
		mode.host_on_smash(int(args[0]), int(args[1]), revenge)
	if kind == "ghost_steal" and is_host:
		mode.host_on_ghost_steal(int(args[0]), int(args[1]))
	if kind == "hit" and is_host:
		mode.host_on_hit(int(args[0]))
	event_applied.emit(kind, args)

## A kart jumped (respawn): restart its interpolation so it doesn't glide across the map.
func on_kart_teleported(kart_id: int) -> void:
	if net_view != null:
		net_view.teleported(kart_id)
	if _interps.has(kart_id):
		_interps[kart_id] = SnapshotInterpolator.new()

## Client: host tick being displayed right now (interpolation delay included).
func display_host_tick() -> float:
	if is_host:
		return float(tick)
	var ms := Time.get_ticks_msec() + _clock_offset_ms - NetConstants.INTERP_DELAY_MS
	return ms * NetConstants.TICK_RATE / 1000.0

func build_snapshot() -> Snapshot:
	var s := Snapshot.new()
	s.tick = tick
	for kart_id: int in karts:
		s.karts.append((karts[kart_id] as Kart).to_state(kart_id, int(_last_seq.get(kart_id, 0))))
	return s

# ---------------------------------------------------------------- client

func client_spawn(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3, heading: float,
		look: Dictionary = {}) -> void:
	if karts.has(kart_id):
		return
	_spawn_local(kart_id, owner_peer, kart_name, pos, heading, true, look)
	var interp := SnapshotInterpolator.new()
	if owner_peer == multiplayer.get_unique_id():
		# Own kart: smallest buffer for responsiveness (no client prediction; DECISIONS.md M4-13).
		interp.delay_ms = NetConstants.INTERP_DELAY_MIN_MS
	_interps[kart_id] = interp

func client_despawn(kart_id: int) -> void:
	_remove_kart(kart_id)

func client_snapshot(data: PackedByteArray) -> void:
	var s := Snapshot.decode(data)
	_last_snapshot_ms = Time.get_ticks_msec()
	if not _receiver.accept(s):
		return
	var host_ms := NetConstants.tick_to_ms(s.tick)
	var local_ms := Time.get_ticks_msec() * 1.0
	var sample := host_ms - local_ms
	if not _clock_synced or absf(sample - _clock_offset_ms) > CLOCK_SNAP_MS:
		_clock_offset_ms = sample
		_clock_synced = true
	else:
		_clock_offset_ms = lerpf(_clock_offset_ms, sample, CLOCK_SMOOTHING)
	if net_view != null:
		net_view.on_snapshot(s)
		snapshot_received.emit(s.tick)
		return
	for k in s.karts:
		if _interps.has(k.id):
			(_interps[k.id] as SnapshotInterpolator).push(host_ms, k.position, k.velocity, k.rotation, k.flags)
			(karts[k.id] as Kart).apply_snapshot_extra(k)
	snapshot_received.emit(s.tick)

## Inputs travel unreliably: a Fire press is held for at least FIRE_LATCH_TICKS in total so one lost
## packet can't swallow it (the host fires on the edge: still one shot). Only short presses are topped
## up: a long hold already reached the host many times, and stretching it would add a full-auto shot.
func apply_fire_latch(frame: InputFrame) -> InputFrame:
	if frame.fire:
		if _fire_held == 0:
			_latched_rear = frame.rear_modifier
		_fire_held += 1
		_fire_latch = maxi(0, NetConstants.FIRE_LATCH_TICKS - _fire_held)
	else:
		_fire_held = 0
		if _fire_latch > 0:
			_fire_latch -= 1
			frame.fire = true
			frame.rear_modifier = _latched_rear
	return frame

func _client_tick() -> void:
	combat.tick_hulls(1.0 / NetConstants.TICK_RATE)  # display timers (respawn, shields)
	if _last_snapshot_ms == 0 or _stalled():
		_last_snapshot_ms = Time.get_ticks_msec()  # grace from match start / after our own stall
	elif Time.get_ticks_msec() - _last_snapshot_ms > NetConstants.HOST_SILENT_DROP_MS:
		Net.host_timed_out()
		return
	var frame: InputFrame
	if local_kart_id != -1:
		frame = apply_fire_latch(input_source.call(tick))
		Net.send_input(local_kart_id, frame)
		if karts.has(local_kart_id):
			# Remote karts don't simulate; this only feeds the camera (look-back) and wheel visuals.
			(karts[local_kart_id] as Kart).set_input(frame)
	if mode != null:
		mode.client_tick(1.0 / NetConstants.TICK_RATE)
	if net_view != null:
		net_view.tick(frame)
		return
	if not _clock_synced:
		return
	var now := Time.get_ticks_msec() + _clock_offset_ms
	for kart_id: int in _interps:
		if not karts.has(kart_id):
			continue
		var st := (_interps[kart_id] as SnapshotInterpolator).sample_at(now)
		if not st.is_empty():
			(karts[kart_id] as Kart).apply_remote_state(st["position"], st["velocity"], st["rotation"], st["flags"])
	combat.update_visuals(display_host_tick())
	if karts.has(local_kart_id):  # the crosshair's lock sticks like the host's (display only)
		combat.track_assist(local_kart_id, (karts[local_kart_id] as Kart).get_input().rear_modifier, tick)

# ---------------------------------------------------------------- shared

func _physics_process(_delta: float) -> void:
	tick += 1
	if is_host:
		_host_tick()
	else:
		_client_tick()

func _spawn_local(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3, heading: float,
		as_remote: bool, look: Dictionary = {}) -> void:
	var kart: Kart
	if redline():
		kart = (load(Redline.CAR_SCENE) as PackedScene).instantiate()
		(kart as RedlineCar).setup_car(look.get(RedlineCars.LOOK_KEY, {}))
	else:
		kart = KART_SCENE.instantiate()
	kart.name = "Kart%d" % kart_id
	kart.remote = as_remote
	kart.position = pos
	kart.rotation.y = heading
	looks[kart_id] = look if not look.is_empty() else Prefs.GARAGE.bot_look(kart_id)
	(kart.get_node("Visual") as KartVisual).look = looks[kart_id]
	arena.add_child(kart)
	karts[kart_id] = kart
	owners[kart_id] = owner_peer
	names[kart_id] = kart_name
	kart.visual.apply_look(looks[kart_id], kart_id)
	combat.register_kart(kart_id)
	mode.add_kart(kart_id)
	if owner_peer == multiplayer.get_unique_id() and owner_peer != BOT_OWNER:
		local_kart_id = kart_id
		kart.visual.is_local = true
		if GreyboxArena.wants_dressing():
			_camera = RedlineCamera.new() if redline() else KartCamera.new()
			add_child(_camera)
			_camera.follow(kart)
			if not redline():  # RedlineFx has its own wind, rain and speed effects
				var fx := CameraFx.new()
				fx.name = "CameraFx"
				_camera.lens().add_child(fx)
				fx.setup(kart, arena)
			_camera.lens().doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP  # 1.0.12: engines passing by (both move on physics ticks)
			if juice != null:
				juice.camera = _camera
			if redline_fx != null:
				redline_fx.camera = _camera
		if mode is RaceMode and not redline():  # 1.0.4: wind in the slipstream
			var wind := SlipstreamSound.new()
			wind.name = "Slipstream"
			add_child(wind)
			wind.setup(self, kart_id)
	if force_audio or DisplayServer.get_name() != "headless":  # 1.0.12: every car's own engine
		var engine := RedlineEngineSound.new() if redline() else EngineSound.new()
		engine.name = "Engine"
		kart.visual.add_child(engine)
		var voice := RedlineDriveState.engine_voice(kart) if redline() else EngineSound.voice_for(kart.visual.car_index)
		engine.setup(kart, voice, kart_id == local_kart_id)
		if not redline():  # RedlineFx lights its own backfires and RedlineSound has the tyres
			engine.popped.connect(kart.visual.backfire)  # 1.0.18: flame at the tips
			var tyres := TyreSound.new()  # 1.0.13
			tyres.name = "Tyres"
			kart.visual.add_child(tyres)
			tyres.setup(kart, arena, kart_id == local_kart_id)
	kart_spawned.emit(kart_id)

func _remove_kart(kart_id: int) -> void:
	if not karts.has(kart_id):
		return
	(karts[kart_id] as Kart).queue_free()
	karts.erase(kart_id)
	owners.erase(kart_id)
	names.erase(kart_id)
	_interps.erase(kart_id)
	if net_view != null:
		net_view.forget(kart_id)
	_inputs.erase(kart_id)
	_bots.erase(kart_id)
	combat.unregister_kart(kart_id)
	mode.remove_kart(kart_id)
	if kart_id == local_kart_id:
		local_kart_id = -1
	kart_removed.emit(kart_id)
