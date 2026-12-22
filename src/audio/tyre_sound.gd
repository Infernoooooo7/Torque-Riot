class_name TyreSound
extends Node3D
## 1.0.13: what a car's tyres say. They squeal when the car slides sideways or drifts, rumble over the
## kerbs in the bends, crunch on the run-off past the road edge, and hiss on a wet road (the weather
## shift on maps where it rains). Four seamless synthesised loops shared by every car (built in the menu
## warm-up); your car plays all four, the others only their squeal.

const KINDS: PackedStringArray = ["squeal", "rumble", "crunch", "hiss", "scrape"]
const RATE := 22050
const LOOP_SECONDS := 1.0
const SLIP_START := 2.0  ## m/s sideways before the tyres start to squeal
const SLIP_FULL := 6.0  ## m/s sideways: full squeal
const DRIFT_SQUEAL := 0.6  ## a drift squeals at least this much...
const DRIFT_TIER_SQUEAL := 0.12  ## ...and more with each charged tier
const SQUEAL_SPEED := 3.0  ## m/s: below this a slide is too slow to squeal fully
const HALF_TRACK := 0.62  ## m from the kart's centre to a wheel (as Juice.REAR_AXLE)
const FULL_SPEED := 8.0  ## m/s: surface sounds at full level from here
const RUMBLE_RIDGE := 0.6  ## m between the ridges of a kerb
const RUMBLE_HZ := 20.0  ## thumps per second in the rumble loop at pitch 1
const WET := 0.5  ## arena wetness above this: the road is wet
const FOLLOW := 14.0  ## /s, levels chasing their targets
const LEVEL_DB := {"squeal": -5.0, "rumble": -3.0, "crunch": -6.0, "hiss": -9.0, "scrape": -2.0}
const WALL_TOUCH := 0.2  ## m: the car's side this close to a barrier face grinds it (1.0.19)
const SCRAPE_SPEED := 3.0  ## m/s: slower than this it only rubs
const SILENT_DB := -80.0

var kart: Kart
var arena: GreyboxArena
var local: bool = false
var squeal: float = 0.0
var rumble: float = 0.0
var crunch: float = 0.0
var hiss: float = 0.0
var scrape: float = 0.0  ## 1.0.19: grinding a barrier
var _wall_side: float = 0.0  ## which side touches (1 right, -1 left, 0 none)
var _players: Dictionary = {}  ## kind -> AudioStreamPlayer3D
var _hint: int = -1  ## nearest centreline sample, carried between frames (race tracks)
var _share := Vector2.ZERO  ## last kerb / run-off reading
var _surface_tick: int = 0
const OPPONENT_SURFACE_EVERY := 4  ## frames between surface readings for other cars

static var _loops := SoundCache.new()  ## kind -> AudioStreamWAV

func setup(p_kart: Kart, p_arena: GreyboxArena, p_local: bool) -> void:
	kart = p_kart
	arena = p_arena
	local = p_local
	for kind in KINDS:
		if not local and kind != "squeal":
			continue  # opponents: the squeal carries; the rest is your own car's feel
		var p := AudioStreamPlayer3D.new()
		p.name = kind.capitalize()
		p.bus = "SFX"
		p.stream = loop_for(kind)
		p.unit_size = EngineSound.UNIT_SIZE
		p.max_distance = EngineSound.MAX_DISTANCE
		p.attenuation_filter_cutoff_hz = Audio.MUFFLE_HZ
		p.attenuation_filter_db = Audio.MUFFLE_DB
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED if local else AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		p.volume_db = SILENT_DB
		add_child(p)
		p.play()
		p.stream_paused = true  # starts silent
		_players[kind] = p

func _process(delta: float) -> void:
	if not is_instance_valid(kart):
		return
	var v := kart.get_velocity()
	var flat := Vector3(v.x, 0.0, v.z)
	var speed := flat.length()
	var fwd := kart.forward_dir()
	var slip := (flat - fwd * flat.dot(fwd)).length()
	var want := {"squeal": 0.0, "rumble": 0.0, "crunch": 0.0, "hiss": 0.0, "scrape": 0.0}
	var on_ground := kart.remote or kart.is_grounded()  # snapshot cars don't probe the ground here
	if on_ground and not kart.ghost and not kart.disabled:
		var sq := clampf((slip - SLIP_START) / (SLIP_FULL - SLIP_START), 0.0, 1.0)
		if kart.is_drifting():
			sq = maxf(sq, DRIFT_SQUEAL + DRIFT_TIER_SQUEAL * kart.drift_tier)
		want["squeal"] = minf(1.0, sq) * clampf(speed / SQUEAL_SPEED, 0.0, 1.0)
		var pace := clampf(speed / FULL_SPEED, 0.0, 1.0)
		# 1.0.20: other cars only squeal audibly; their surfaces are read every few frames.
		_surface_tick = (_surface_tick + 1) % OPPONENT_SURFACE_EVERY
		if local or _surface_tick == 0:
			_share = _surfaces(fwd)
		var share := _share
		want["rumble"] = share.x * pace
		want["crunch"] = share.y * pace
		if arena != null and arena.wetness > WET and arena.theme != null and arena.theme.wet_weather:
			want["hiss"] = pace * (1.0 - share.y)
		if _wall_side != 0.0 and speed > SCRAPE_SPEED:
			want["scrape"] = clampf(speed / FULL_SPEED, 0.0, 1.0)
	var k := 1.0 - exp(-FOLLOW * delta)
	squeal = lerpf(squeal, want["squeal"], k)
	rumble = lerpf(rumble, want["rumble"], k)
	crunch = lerpf(crunch, want["crunch"], k)
	hiss = lerpf(hiss, want["hiss"], k)
	scrape = lerpf(scrape, want["scrape"], k)
	var levels := {"squeal": squeal, "rumble": rumble, "crunch": crunch, "hiss": hiss, "scrape": scrape}
	var pitch := {"squeal": 0.9 + 0.2 * squeal,
		"rumble": clampf(speed / RUMBLE_RIDGE / RUMBLE_HZ, 0.3, 3.0),
		"crunch": 0.8 + 0.4 * clampf(speed / FULL_SPEED, 0.0, 1.0),
		"hiss": 0.7 + 0.5 * clampf(speed / FULL_SPEED, 0.0, 1.0),
		"scrape": 0.8 + 0.4 * clampf(speed / FULL_SPEED, 0.0, 1.0)}
	for kind: String in _players:
		var p := _players[kind] as AudioStreamPlayer3D
		var lv: float = levels[kind]
		p.stream_paused = lv < EngineSound.AUDIBLE  # 1.0.20: silent loops don't run
		if not p.stream_paused:
			p.volume_db = float(LEVEL_DB[kind]) + linear_to_db(lv) + (0.0 if local else EngineSound.OPPONENT_DB)
			p.pitch_scale = pitch[kind]

## Share of the two wheel tracks on a kerb (x) and on the run-off (y). Only race circuits have either.
func _surfaces(fwd: Vector3) -> Vector2:
	var t := arena as RaceTrack
	if t == null:
		return Vector2.ZERO
	var c := kart.get_kart_position()
	_hint = t.path.closest(c, _hint)
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var lat := t.path.lateral(c, _hint)
	_wall_side = 0.0
	if t.wall_gap(c, _hint) < kart.tuning.ball_radius + WALL_TOUCH:
		_wall_side = signf(lat)
	var out := Vector2.ZERO
	for side: float in [-1.0, 1.0]:
		match t.surface_at(c + right * HALF_TRACK * side, _hint):
			RaceTrack.SURFACE_KERB:
				out.x += 0.5
			RaceTrack.SURFACE_OFF:
				out.y += 0.5
	return out

## Where the car touches the barrier (for sparks): its side, at the barrier face.
func wall_point() -> Vector3:
	var t := arena as RaceTrack
	var c := kart.get_kart_position()
	if t == null or _wall_side == 0.0:
		return c
	return c + t.path.right_at(_hint) * _wall_side * kart.tuning.ball_radius + Vector3.UP * 0.25

# ---------------------------------------------------------------- synthesis (once, shared by every car)

static func loop_for(kind: String) -> AudioStreamWAV:
	if _loops.has(kind):
		return _loops.at(kind)
	var n := int(LOOP_SECONDS * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var x := PackedFloat32Array()
	x.resize(n)
	match kind:
		"squeal":  # rubber skipping on asphalt: narrow tones over noise, chattering three times a loop
			for i in n:
				x[i] = rng.randf_range(-1.0, 1.0)
			var a := _band(x, 950.0, 35.0)
			var b := _band(x, 1900.0, 80.0)
			var c := _band(x, 2850.0, 160.0)
			for i in n:
				var chatter := 0.65 + 0.35 * sin(TAU * 3.0 * i / n) * sin(TAU * 7.0 * i / n)
				x[i] = (a[i] + b[i] * 0.4 + c[i] * 0.2) * chatter
		"rumble":  # kerb ridges: a train of low thumps (wrapping round the loop)
			var gap := n / int(RUMBLE_HZ * LOOP_SECONDS)
			for k in int(RUMBLE_HZ * LOOP_SECONDS):
				var amp := 1.0 + rng.randf_range(-0.15, 0.15)
				for j in gap:
					var t := float(j) / RATE
					x[(k * gap + j) % n] += amp * exp(-t / 0.012) * (sin(TAU * 75.0 * t) + 0.25 * rng.randf_range(-1.0, 1.0))
		"crunch":  # gravel: sparse sharp ticks over a low grind
			var grind := PackedFloat32Array()
			grind.resize(n)
			for i in n:
				grind[i] = rng.randf_range(-1.0, 1.0)
				if rng.randf() < 400.0 / RATE:
					var amp := rng.randf_range(0.3, 1.0)
					for j in 40:
						x[(i + j) % n] += amp * exp(-j / 6.0) * rng.randf_range(-1.0, 1.0)
			var ticks := _band(x, 2200.0, 2500.0)
			var low := _band(grind, 180.0, 200.0)
			for i in n:
				x[i] = ticks[i] + low[i] * 0.5
		"scrape":  # 1.0.19: bodywork grinding a barrier: metallic tones over harsh noise, juddering
			for i in n:
				x[i] = rng.randf_range(-1.0, 1.0)
			var m1 := _band(x, 1250.0, 120.0)
			var m2 := _band(x, 2700.0, 180.0)
			var m3 := _band(x, 4100.0, 300.0)
			var grit := _band(x, 2000.0, 3000.0)
			for i in n:
				var judder := 0.7 + 0.3 * sin(TAU * 13.0 * i / n) * sin(TAU * 29.0 * i / n)
				x[i] = (m1[i] + m2[i] * 0.8 + m3[i] * 0.5 + grit[i] * 0.4) * judder
		"hiss":  # tyres through standing water: a broad high wash
			for i in n:
				x[i] = rng.randf_range(-1.0, 1.0)
			x = _band(x, 3500.0, 4000.0)
	var peak := 0.0
	for i in n:
		peak = maxf(peak, absf(x[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(x[i] * 0.8 / maxf(peak, 0.0001), -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	_loops.put(kind, w)
	return w

## Band-pass a loop (two-pole resonator), run twice round it so the output joins at the seam.
static func _band(x: PackedFloat32Array, freq: float, bw: float) -> PackedFloat32Array:
	var n := x.size()
	var r := exp(-PI * bw / RATE)
	var c := 2.0 * r * cos(TAU * freq / RATE)
	var rr := r * r
	var g := 1.0 - r
	var y1 := 0.0
	var y2 := 0.0
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n * 2:
		var y := g * x[i % n] + c * y1 - rr * y2
		y2 = y1
		y1 = y
		if i >= n:
			out[i - n] = y
	return out

static func warm_steps() -> Array[Callable]:
	var steps: Array[Callable] = []
	for kind in KINDS:
		steps.append(loop_for.bind(kind))
	return steps
