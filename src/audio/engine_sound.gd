class_name EngineSound
extends Node3D
## A car's engine (SPEC §9; 1.0.12 rewrite). Each car has a voice (data/engines, CarRoster.engines):
## exhaust pulses once per cylinder per engine cycle, shaped by a resonance, with the voice's own
## rev range and gearbox. Two seamless loops per voice are synthesised once (in the menu warm-up),
## one near idle and one high in the range; the revs pitch them and cross-fade between them, so no
## per-sample script runs in a race. Every car has one: opponents are positional and doppler-shifted
## as they pass. Turbo whistle and blow-off, supercharger whine (1.0.27), lift-off pops, a short dip on
## each upshift.

const RATE := 22050
const LOOP_SECONDS := 1.0  ## long enough that the pulse-to-pulse variation doesn't audibly repeat
const LOW_AT := 1.6  ## the low loop is recorded at idle x this
const HIGH_AT := 0.62  ## the high loop at redline x this
const TOP_REDLINE := 1.04  ## share of top speed where top gear reaches the redline
const UPSHIFT_AT := 0.97  ## of the redline
const DOWNSHIFT_AT := 0.62  ## revs in the gear below this share of the redline...
const DOWN_ROOM := 0.88  ## ...and the gear below would stay under this: drop a gear
const LAUNCH := 0.35  ## first gear off the line: the clutch slips, revs rise with the throttle
const RPM_FOLLOW := 14.0  ## /s, revs chasing their target
const LOAD_FOLLOW := 10.0  ## /s
const OFF_LOAD_DB := -7.0  ## coasting is quieter than pulling
const OPPONENT_DB := -3.0  ## your own car stays the loudest
const SHIFT_CUT := 0.08  ## s of the ignition cut on an upshift
const SHIFT_DIP_DB := -8.0
const UNIT_SIZE := 6.0
const MAX_DISTANCE := 70.0
const SILENT_DB := -80.0
const AUDIBLE := 0.01  ## 1.0.20: a loop below this gain is paused, not mixed at -80 dB
const REMOTE_FULL_ACCEL := 6.0  ## m/s² that reads as full throttle on a car we only see in snapshots
const CRUISE_LOAD := 0.6  ## holding top speed still needs throttle
const TURBO_HZ := 2400.0
const TURBO_SPOOL := 3.0  ## /s, boost building up (lag)
const TURBO_DUMP := 12.0  ## /s, boost falling when you lift
const TURBO_DB := -14.0  ## whistle at full boost and turbo = 1
const LIFT_HIGH := 0.6  ## load above this, then...
const LIFT_LOW := 0.15  ## ...below it: a lift-off
const POP_REVS := 0.55  ## of the redline: high enough for pops
const POP_WINDOW := 0.8  ## s after a lift-off that the exhaust may pop
const POP_RATE := 12.0  ## pops/s at crackle 1
const BLOWOFF_BOOST := 0.5
const BLOWER_HZ := 1900.0  ## supercharger whine at the redline; belt-driven, so it scales with the revs
const BLOWER_DB := -13.0  ## whine at the redline, full throttle and supercharger = 1
const BLOWER_OFF_LOAD := 0.35  ## off the throttle the blower still spins, but moves no air: quieter
const SHIFT_POP_CRACKLE := 0.4  ## voices this crackly also pop on an upshift

signal popped  ## the exhaust banged (lift-off crackle or a crackly upshift): the car shows a flame (1.0.18)

var kart: Kart
var voice: EngineVoice
var local: bool = false
var rpm: float = 0.0
var gear: int = 1
var load: float = 0.0
var boost: float = 0.0
var upshifts: int = 0
var pops: int = 0
var blowoffs: int = 0
var whine: float = 0.0  ## supercharger whine level now (0..1; 0 without one)

var _low: AudioStreamPlayer3D
var _high: AudioStreamPlayer3D
var _turbo: AudioStreamPlayer3D
var _blower: AudioStreamPlayer3D
var _fx: AudioStreamPlayer3D
var _cut: float = 0.0
var _lift: float = 0.0
var _pulling: bool = false
var _peak_boost: float = 0.0  ## highest boost in the current pull (the valve vents what was built)
var _last_speed: float = 0.0
var _rng := RandomNumberGenerator.new()

static var _loops := SoundCache.new()  ## loop_key -> AudioStreamWAV
static var _voices: Dictionary = {}  ## car index -> EngineVoice

## The engine voice of a car in the Garage roster.
static func voice_for(car_index: int) -> EngineVoice:
	var cars := Prefs.GARAGE.CARS
	var i := posmod(car_index, cars.count())
	if not _voices.has(i):
		var id := cars.engines[i] if i < cars.engines.size() else "v8_crossplane"
		_voices[i] = load("res://data/engines/%s.tres" % id)
	return _voices[i]

func setup(p_kart: Kart, p_voice: EngineVoice, p_local: bool) -> void:
	kart = p_kart
	local = p_local
	_rng.randomize()
	_low = _player("Low")
	_high = _player("High")
	_turbo = _player("Turbo")
	_blower = _player("Blower")
	_fx = _player("Fx")
	_fx.max_polyphony = 3
	set_voice(p_voice)

func _player(n: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = n
	p.bus = "SFX"
	p.unit_size = UNIT_SIZE
	p.max_distance = MAX_DISTANCE
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.attenuation_filter_cutoff_hz = Audio.MUFFLE_HZ  # far engines lose their highs, like far shots (1.0.4)
	p.attenuation_filter_db = Audio.MUFFLE_DB
	# Your own engine rides with the camera; opponents shift pitch as they pass.
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED if local else AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(p)
	return p

func set_voice(v: EngineVoice) -> void:
	voice = v
	rpm = v.idle_rpm
	gear = 1
	_low.stream = loop_for(v, 0)
	_high.stream = loop_for(v, 1)
	_low.volume_db = SILENT_DB
	_high.volume_db = SILENT_DB
	_low.play()
	_high.play()
	_turbo.stop()
	if v.turbo > 0.0:
		_turbo.stream = turbo_loop()
		_turbo.volume_db = SILENT_DB
		_turbo.play()
	_blower.stop()
	whine = 0.0
	if v.supercharger > 0.0:
		_blower.stream = blower_loop()
		_blower.volume_db = SILENT_DB
		_blower.play()

func seed_rng(s: int) -> void:
	_rng.seed = s

func doppler() -> int:
	return _low.doppler_tracking

# ---------------------------------------------------------------- revs and gears (pure)

## Top speed of a gear as a share of the car's top speed: geometric steps, like a real gearbox.
static func gear_top(gear_n: int, v: EngineVoice) -> float:
	if v.gears <= 1:
		return TOP_REDLINE
	var r := pow(v.first_gear_top / TOP_REDLINE, 1.0 / (v.gears - 1))
	return TOP_REDLINE * pow(r, v.gears - clampi(gear_n, 1, v.gears))

## Engine speed in a gear at a speed (share of top speed); in first gear the throttle revs it up
## while the clutch slips off the line.
static func rpm_at(speed_ratio: float, gear_n: int, v: EngineVoice, throttle: float = 0.0) -> float:
	var r := v.redline_rpm * absf(speed_ratio) / gear_top(gear_n, v)
	if gear_n <= 1:
		r = maxf(r, v.idle_rpm + clampf(throttle, 0.0, 1.0) * LAUNCH * (v.redline_rpm - v.idle_rpm))
	return clampf(r, v.idle_rpm, v.redline_rpm)

## Exhaust pulses per second at an engine speed (one per cylinder every two crank turns).
static func firing_hz(p_rpm: float, v: EngineVoice) -> float:
	return p_rpm / 120.0 * maxi(1, v.cylinders)

## The engine's pitch (firing frequency, Hz) at a speed, in the gear it holds while accelerating from
## a standstill. Default: the Scrap Kart's single, which has no gearbox.
static func pitch_hz(speed: float, max_speed: float, v: EngineVoice = null) -> float:
	var voice_v := v if v != null else voice_for(0)
	var ratio := absf(speed) / maxf(max_speed, 0.1)
	return firing_hz(rpm_at(ratio, next_gear(ratio, 1, voice_v), voice_v), voice_v)

## Playback pitch of the supercharger whine loop (recorded at the redline): it turns with the crank.
static func blower_pitch(p_rpm: float, v: EngineVoice) -> float:
	return p_rpm / v.redline_rpm

## The gear to be in at this speed, from the current one (shifts up near the redline, down only
## when the gear below has room, so a steady speed never hunts between two gears).
static func next_gear(speed_ratio: float, gear_n: int, v: EngineVoice) -> int:
	var g := clampi(gear_n, 1, maxi(1, v.gears))
	while g < v.gears and rpm_at(speed_ratio, g, v) >= UPSHIFT_AT * v.redline_rpm:
		g += 1
	while g > 1 and rpm_at(speed_ratio, g, v) < DOWNSHIFT_AT * v.redline_rpm \
			and rpm_at(speed_ratio, g - 1, v) < DOWN_ROOM * v.redline_rpm:
		g -= 1
	return g

# ---------------------------------------------------------------- per frame (presentation only)

func _process(delta: float) -> void:
	if voice == null or not is_instance_valid(kart):
		return
	var k := kart
	var max_speed: float = k.tuning.max_speed
	var speed: float = k.get_speed()
	var ratio := absf(speed) / maxf(max_speed, 0.1)
	var target_load := _throttle(k, speed, ratio, delta)
	load = lerpf(load, target_load, 1.0 - exp(-LOAD_FOLLOW * delta))
	# A lift-off is the throttle snapping shut; for cars seen only in snapshots, the smoothed estimate.
	var lift_signal := load if (k.remote and not local) else target_load
	var g := next_gear(ratio, gear, voice)
	if g > gear:
		upshifts += 1
		_cut = SHIFT_CUT
		if voice.crackle >= SHIFT_POP_CRACKLE:
			_pop()
	gear = g
	var target := rpm_at(ratio, gear, voice, load)
	rpm = lerpf(rpm, target, 1.0 - exp(-RPM_FOLLOW * delta))
	_cut = maxf(0.0, _cut - delta)
	_update_turbo_and_pops(delta, lift_signal)
	_mix(k.ghost or k.disabled)

## How hard the engine is pulling (0..1): the input for your car and the cars the host drives,
## otherwise read from how the car speeds up (snapshots carry no throttle).
func _throttle(k: Kart, speed: float, ratio: float, delta: float) -> float:
	var t := 0.0
	if k.remote and not local:
		var accel := (absf(speed) - absf(_last_speed)) / maxf(delta, 0.001)
		t = clampf(accel / REMOTE_FULL_ACCEL, 0.0, 1.0)
		if ratio > 0.85 and accel > -1.0:
			t = maxf(t, CRUISE_LOAD)
	else:
		var f: InputFrame = k.get_input()
		t = absf(f.throttle) if (f.throttle < 0.0) == (speed < -0.5) else 0.0
		t = maxf(t, k.grid_throttle)  # 1.0.21: revving on the grid
	_last_speed = speed
	return t

func _update_turbo_and_pops(delta: float, lift_signal: float) -> void:
	var revs := rpm / voice.redline_rpm
	if voice.turbo > 0.0:
		var want := load * clampf((revs - 0.3) / 0.5, 0.0, 1.0)
		boost = lerpf(boost, want, 1.0 - exp(-(TURBO_SPOOL if want > boost else TURBO_DUMP) * delta))
	if lift_signal > LIFT_HIGH:
		_pulling = true
		_peak_boost = maxf(_peak_boost, boost)
	elif lift_signal < LIFT_LOW and _pulling:  # a lift-off
		_pulling = false
		if voice.turbo > 0.0 and _peak_boost > BLOWOFF_BOOST:
			blowoffs += 1
			_play_fx("blow_off", 1.0)
		_peak_boost = 0.0
		if revs > POP_REVS:
			_lift = POP_WINDOW
	if _lift > 0.0:
		_lift -= delta
		if _rng.randf() < voice.crackle * POP_RATE * delta:
			_pop()

func _pop() -> void:
	pops += 1
	_play_fx("exhaust_pop", _rng.randf_range(0.8, 1.25))
	popped.emit()

func _play_fx(clip: String, pitch: float) -> void:
	_fx.stream = SfxSynth.get_stream(clip)
	_fx.pitch_scale = pitch
	_fx.volume_db = voice.volume_db + (0.0 if local else OPPONENT_DB)
	_fx.play()

func _mix(silent: bool) -> void:
	if silent:
		_low.stream_paused = true  # 1.0.20: the mixer skips paused loops; -80 dB still costs
		_high.stream_paused = true
		_turbo.stream_paused = true
		_blower.stream_paused = true
		return
	var low_rpm := loop_rpm(voice, 0)
	var high_rpm := loop_rpm(voice, 1)
	var x := clampf((rpm - low_rpm) / (high_rpm - low_rpm), 0.0, 1.0)
	var base := voice.volume_db + (0.0 if local else OPPONENT_DB) + lerpf(OFF_LOAD_DB, 0.0, load) \
		+ (SHIFT_DIP_DB if _cut > 0.0 else 0.0)
	_low.pitch_scale = rpm / low_rpm
	_high.pitch_scale = rpm / high_rpm
	var gl := cos(x * PI * 0.5)  # equal-power cross-fade
	var gh := sin(x * PI * 0.5)
	_low.volume_db = base + linear_to_db(maxf(gl, 0.001))
	_high.volume_db = base + linear_to_db(maxf(gh, 0.001))
	_low.stream_paused = gl < AUDIBLE
	_high.stream_paused = gh < AUDIBLE
	if voice.turbo > 0.0:
		_turbo.pitch_scale = 0.5 + boost
		_turbo.volume_db = TURBO_DB + linear_to_db(maxf(voice.turbo * boost, 0.001)) + (0.0 if local else OPPONENT_DB)
		_turbo.stream_paused = voice.turbo * boost < AUDIBLE
	if voice.supercharger > 0.0:  # louder high in the revs and under load (it's compressing air then)
		var revs := clampf(rpm / voice.redline_rpm, 0.0, 1.0)
		whine = voice.supercharger * revs * revs * lerpf(BLOWER_OFF_LOAD, 1.0, load)
		_blower.pitch_scale = blower_pitch(rpm, voice)
		_blower.volume_db = BLOWER_DB + linear_to_db(maxf(whine, 0.001)) + (0.0 if local else OPPONENT_DB) \
			+ (SHIFT_DIP_DB if _cut > 0.0 else 0.0)
		_blower.stream_paused = whine < AUDIBLE

# ---------------------------------------------------------------- synthesis (once per voice)

static func loop_key(v: EngineVoice, layer: int) -> String:
	return "%s#%d" % [v.resource_path, layer]

## The revs a loop is recorded at (pitch 1.0): a whole number of samples per engine cycle.
static func loop_rpm(v: EngineVoice, layer: int) -> float:
	var want := v.idle_rpm * LOW_AT if layer == 0 else v.redline_rpm * HIGH_AT
	var cycle := maxi(8, roundi(RATE * 120.0 / want))
	return RATE * 120.0 / cycle

## A seamless loop of the engine at loop_rpm(v, layer): one exhaust pulse per cylinder per cycle (two
## crank turns), unevenly spaced and levelled per the voice, through two exhaust resonances.
static func loop_for(v: EngineVoice, layer: int) -> AudioStreamWAV:
	var key := loop_key(v, layer)
	if _loops.has(key):
		return _loops.at(key)
	var cycle := roundi(RATE * 120.0 / loop_rpm(v, layer))
	var cycles := maxi(1, roundi(LOOP_SECONDS * RATE / cycle))
	var n := cycle * cycles
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(v.resource_path)  # the same engine every run
	var cyl := maxi(1, v.cylinders)
	var interval := float(cycle) / cyl
	var offsets := PackedFloat32Array()
	var levels := PackedFloat32Array()
	for c in cyl:
		offsets.append(0.0 if c == 0 else rng.randf_range(-v.uneven, v.uneven))
		levels.append(1.0 + rng.randf_range(-0.5, 0.5) * v.rough)
	var rasp := minf(1.0, v.rasp + (0.15 if layer == 1 else 0.0))  # harder pulses high in the range
	var ex := PackedFloat32Array()
	ex.resize(n)
	var pulse := maxi(3, int(interval * 0.45))
	for k in cycles:
		for c in cyl:
			var at := int(k * cycle + (c + offsets[c]) * interval)
			var amp := levels[c] * (1.0 + rng.randf_range(-0.12, 0.12) * v.rough)
			for j in pulse:
				var e := exp(-3.0 * j / pulse)
				ex[posmod(at + j, n)] += amp * e * ((1.0 - rasp) + rasp * rng.randf_range(-1.0, 1.0))
	# Two passes round the loop: the filters' state at the seam is the steady state, so it loops clean.
	var fire_hz := firing_hz(loop_rpm(v, layer), v)
	var f1 := minf(v.body_order * fire_hz, RATE * 0.45)
	var f2 := minf(f1 * 2.7, RATE * 0.45)
	# Two-pole resonators (as SfxSynth._reson), coefficients worked out once: this loop is the cost.
	var r1 := exp(-PI * (f1 / maxf(v.body_q, 0.5)) / RATE)
	var c1 := 2.0 * r1 * cos(TAU * f1 / RATE)
	var r2 := exp(-PI * (f2 / maxf(v.body_q * 1.5, 0.5)) / RATE)
	var c2 := 2.0 * r2 * cos(TAU * f2 / RATE)
	var rr1 := r1 * r1
	var rr2 := r2 * r2
	var a1 := 0.0
	var b1 := 0.0
	var a2 := 0.0
	var b2 := 0.0
	var dc_in := 0.0  # DC blocker: last input, last output
	var dc_out := 0.0
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n * 2:
		var x := ex[i % n]
		var y1 := (1.0 - r1) * x + c1 * a1 - rr1 * b1
		b1 = a1
		a1 = y1
		var y2 := (1.0 - r2) * x + c2 * a2 - rr2 * b2
		b2 = a2
		a2 = y2
		var y := y1 * 2.0 + y2 * 0.7 + 0.25 * x  # body, upper formant, a little of the raw pulse
		var d := y - dc_in + 0.995 * dc_out
		dc_in = y
		dc_out = d
		if i >= n:
			out[i - n] = d
	var peak := 0.0
	for i in n:
		peak = maxf(peak, absf(out[i]))
	var gain := 0.85 / maxf(peak, 0.0001)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(out[i] * gain, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	_loops.put(key, w)
	return w

## Turbo whistle: a thin seamless whine with a little air in it (pitched with the boost).
static func turbo_loop() -> AudioStreamWAV:
	if _loops.has("turbo"):
		return _loops.at("turbo")
	var n := int(LOOP_SECONDS * RATE)
	var hz := roundf(TURBO_HZ * n / RATE) * RATE / n  # whole cycles in the loop
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var st := [0.0, 0.0]
	var noise := PackedFloat32Array()
	noise.resize(n)
	for i in n:
		noise[i] = rng.randf_range(-1.0, 1.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n * 2:
		var air := _reson(st, noise[i % n], hz * 1.5, 400.0) * 0.15
		if i >= n:
			var t := float(i - n) / RATE
			var v := sin(TAU * hz * t) * 0.6 + sin(TAU * hz * 2.0 * t) * 0.1 + air
			data.encode_s16((i - n) * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	_loops.put("turbo", w)
	return w

## Supercharger whine: the rotors' gear-like tone with its harmonics, a slow lobe beat and a little air
## (seamless; pitched with the revs, recorded at the redline).
static func blower_loop() -> AudioStreamWAV:
	if _loops.has("blower"):
		return _loops.at("blower")
	var n := int(LOOP_SECONDS * RATE)
	var hz := roundf(BLOWER_HZ * n / RATE) * RATE / n  # whole cycles in the loop
	var beat := roundf(BLOWER_HZ / 6.0 * n / RATE) * RATE / n  # lobes passing: a slow flutter
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := [0.0, 0.0]
	var noise := PackedFloat32Array()
	noise.resize(n)
	for i in n:
		noise[i] = rng.randf_range(-1.0, 1.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n * 2:
		var air := _reson(st, noise[i % n], hz, 300.0) * 0.12
		if i >= n:
			var t := float(i - n) / RATE
			var tone := sin(TAU * hz * t) * 0.5 + sin(TAU * hz * 2.0 * t + 0.4) * 0.22 + sin(TAU * hz * 3.0 * t + 1.1) * 0.1
			var v := tone * (0.85 + 0.15 * sin(TAU * beat * t)) + air
			data.encode_s16((i - n) * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	_loops.put("blower", w)
	return w

## Two-pole resonator, state = [y1, y2] (as SfxSynth._reson, unit gain at the centre).
static func _reson(st: Array, x: float, freq: float, bw: float) -> float:
	var r := exp(-PI * bw / RATE)
	var c := 2.0 * r * cos(TAU * freq / RATE)
	var y := (1.0 - r) * x + c * float(st[0]) - r * r * float(st[1])
	st[1] = st[0]
	st[0] = y
	return y * 2.0

const REV_SECONDS := 1.6
const REV_PEAK := 0.75  ## of the redline: the Garage blip

## A short blip of the throttle on a parked car (Garage preview): idle, rev up, fall back. Rendered
## from the voice's two loops the way a race plays them.
static func rev_clip(v: EngineVoice) -> AudioStreamWAV:
	var key := "rev#" + v.resource_path
	if _loops.has(key):
		return _loops.at(key)
	var lo := _floats(loop_for(v, 0))
	var hi := _floats(loop_for(v, 1))
	var lr := loop_rpm(v, 0)
	var hr := loop_rpm(v, 1)
	var n := int(REV_SECONDS * RATE)
	var pl := 0.0
	var ph := 0.0
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var up := clampf((t - 0.25) / 0.3, 0.0, 1.0) * (1.0 - clampf((t - 0.65) / 0.7, 0.0, 1.0))
		var r := lerpf(v.idle_rpm, v.redline_rpm * REV_PEAK, up * up * (3.0 - 2.0 * up))
		var x := clampf((r - lr) / (hr - lr), 0.0, 1.0)
		var level := (0.55 + 0.45 * up) * minf(1.0, (REV_SECONDS - t) * 6.0)
		var y := (lo[int(pl) % lo.size()] * cos(x * PI * 0.5) + hi[int(ph) % hi.size()] * sin(x * PI * 0.5)) * level
		pl += r / lr
		ph += r / hr
		data.encode_s16(i * 2, int(clampf(y, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	_loops.put(key, w)
	return w

static func _floats(w: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w.data.size() / 2)
	for i in out.size():
		out[i] = w.data.decode_s16(i * 2) / 32768.0
	return out

## Every voice's loops (and the whistle), for the menu warm-up: one per call so the menu stays smooth.
static func warm_steps() -> Array[Callable]:
	var steps: Array[Callable] = []
	for i in Prefs.GARAGE.CARS.count():
		var v := voice_for(i)
		for layer in 2:
			steps.append(loop_for.bind(v, layer))
	steps.append(turbo_loop)
	steps.append(blower_loop)
	return steps
