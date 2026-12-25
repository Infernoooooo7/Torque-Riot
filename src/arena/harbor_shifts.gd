class_name HarborShifts
extends Node
## Harbor Shifts (SPEC §5.5): every `interval` s a random enabled shift is announced `warning` s
## ahead, applied, then reverted. Host decides; peers apply events. Fog Bank, Rain Squall,
## Crane Drop, Blackout.

signal announced(kind: String, seconds: float)
signal started(kind: String, duration: float)
signal ended(kind: String)

const KINDS: PackedStringArray = ["fog", "rain", "crane", "blackout"]
const DISPLAY := {"fog": "FOG BANK", "rain": "RAIN SQUALL", "crane": "CRANE DROP", "blackout": "BLACKOUT"}

var def: ShiftDef = preload("res://data/shifts.tres")
var session: MatchSession
var enabled: PackedStringArray = KINDS
var active: String = ""
var pending: String = ""
var _next_at: float = 0.0  ## match seconds of the next warning
var _start_at: float = -1.0
var _end_at: float = -1.0
var _crane_hit_at: float = -1.0
var _crane_points: Array = []
var _clock: float = 0.0
var _crane_nodes: Array[Node3D] = []

func setup(p_session: MatchSession, p_enabled: Array, interval_override: float = 0.0) -> void:
	session = p_session
	def = def.duplicate()
	if interval_override > 0.0:
		def.interval = interval_override
	enabled = PackedStringArray()
	for k in p_enabled:
		if KINDS.has(str(k)):
			enabled.append(str(k))
	_next_at = def.interval - def.warning

## Host clock (called from MatchSession every tick).
func host_tick(delta: float) -> void:
	if enabled.is_empty() or session.mode.over:
		return
	_clock += delta
	if pending == "" and active == "" and _clock >= _next_at:
		var kind := enabled[session.combat.rng.randi_range(0, enabled.size() - 1)]
		session.emit_event("shift_warn", [kind, def.warning])
		_start_at = _clock + def.warning
	elif pending != "" and _clock >= _start_at:
		var kind2 := pending
		var dur := _duration(kind2)
		var extra: Array = []
		if kind2 == "crane":
			extra = _pick_crane_points()
		session.emit_event("shift_start", [kind2, dur, extra])
		_end_at = _clock + dur
		# Shifts START every `interval`: the next warning is due interval - warning after this start.
		_next_at = maxf(_clock + def.interval - def.warning, _end_at)
		_crane_hit_at = _clock + def.crane_telegraph if kind2 == "crane" else -1.0
	elif active != "":
		if _crane_hit_at > 0.0 and _clock >= _crane_hit_at:
			_crane_hit_at = -1.0
			session.emit_event("crane_hit", [])
			for p: Vector3 in _crane_points:
				for id in session.combat.live_karts():
					var kp := session.combat.kart(id).get_kart_position()
					if Vector2(kp.x - p.x, kp.z - p.z).length() <= def.crane_radius:
						session.combat.smash(id, -1)
		if _clock >= _end_at:
			session.emit_event("shift_end", [active])

func _duration(kind: String) -> float:
	match kind:
		"fog":
			return def.fog_duration
		"rain":
			return def.rain_duration
		"blackout":
			return def.blackout_duration
	return def.crane_duration

func _pick_crane_points() -> Array:
	var pts: Array = []
	var half := session.arena.tiles * session.arena.tile_size * 0.5 - def.crane_radius - 2.0
	for i in def.crane_drops:
		pts.append(Vector3(session.combat.rng.randf_range(-half, half), 0.0, session.combat.rng.randf_range(-half, half)))
	return pts

func apply_event(kind: String, a: Array) -> void:
	match kind:
		"shift_warn":
			pending = str(a[0])
			announced.emit(pending, float(a[1]))
			var th := session.arena.theme
			Audio.announce("shift_" + pending, "%s: %s in %d" % [th.shift_title, th.shift_label(pending), int(a[1])])
		"shift_start":
			active = str(a[0])
			pending = ""
			_apply(active, true, a[2])
			started.emit(active, float(a[1]))
		"crane_hit":
			for n in _crane_nodes:
				if is_instance_valid(n):
					var box := n.get_node("Container") as Node3D
					var tw := box.create_tween()
					tw.tween_property(box, "position:y", 1.3, 0.25).set_ease(Tween.EASE_IN)
					var foot := BakedAO.feet("CoverAO", [[Transform3D(), GreyboxArena.COVER]])
					n.add_child(foot)
					foot.transparency = 1.0  # it comes with the container
					tw.parallel().tween_property(foot, "transparency", 0.0, 0.25).set_ease(Tween.EASE_IN)
		"shift_end":
			_apply(str(a[0]), false, [])
			ended.emit(str(a[0]))
			active = ""
		"round_end":
			if active != "":
				_apply(active, false, [])  # results screen shows the normal yard
				ended.emit(active)
				active = ""
			pending = ""

## Race weather for the whole race (1.0.6), applied on every peer from the match settings:
## "storm" = this map's rain / sandstorm / blizzard (wet road, less grip), "fog" = a lasting fog.
func set_weather(kind: String) -> void:
	match kind:
		"storm":
			_apply("rain", true, [])
		"fog":
			var w := GreyboxArena.WEATHER
			session.arena.set_fog_bank(w.fast_fog_sight if session.mode is RedlineMode else w.road_fog_sight)

## Apply or revert a shift's effects on this peer (visuals everywhere, handling on the host).
func _apply(kind: String, on: bool, extra: Array) -> void:
	var arena := session.arena
	match kind:
		"fog":
			var w := GreyboxArena.WEATHER
			var road := w.fast_fog_sight if session.mode is RedlineMode else w.road_fog_sight
			arena.set_fog_bank((road if arena is RaceTrack else w.yard_fog_sight) if on else 0.0)
		"rain":
			session.combat.env_grip_mult = session.mode.def.rain_grip_mult if on else 1.0
			session.combat.env_wet = def.rain_wetness if on else 0.0
			arena.set_rain(on, def.rain_wetness if on else 0.0)
			if arena.theme.weather_fog_mult != 1.0:  # sandstorm / blizzard also cut visibility
				arena.set_fog_mult(arena.theme.weather_fog_mult if on else 1.0)
		"blackout":
			arena.set_floodlights(not on)
		"crane":
			for n in _crane_nodes:
				if is_instance_valid(n):
					n.queue_free()
			_crane_nodes.clear()
			if on:
				_crane_points = extra
				for p: Vector3 in extra:
					_crane_nodes.append(_crane_visual(p))

## Telegraph ring + a container hanging high above the crush zone.
func _crane_visual(p: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "CraneDrop"
	session.arena.add_child(root)
	root.global_position = Vector3(p.x, 0.0, p.z)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = def.crane_radius * 0.9
	torus.outer_radius = def.crane_radius
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.05)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torus.material = mat
	ring.mesh = torus
	ring.position.y = 0.05
	root.add_child(ring)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = GreyboxArena.COVER
	box.mesh = bm
	box.position.y = 18.0
	box.name = "Container"
	root.add_child(box)
	return root
