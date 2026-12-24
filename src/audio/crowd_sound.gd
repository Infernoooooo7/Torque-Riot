class_name CrowdSound
extends Node3D
## 1.0.17: the grandstand crowd, heard. A murmur all race, a roar that swells as cars race past (the
## figures on the stand jump harder with it), and a cheer for the winner. Two seamless synthesised loops
## (built in the menu warm-up) and one cheer clip; presentation only.

const KINDS: PackedStringArray = ["murmur", "roar"]
const RATE := 22050
const LOOP_SECONDS := 2.0
const RANGE := 40.0  ## m: cars nearer than this excite the stand
const FAST := 15.0  ## m/s: a car this fast excites it fully
const RISE := 3.0  ## /s
const FALL := 0.6  ## /s
const CHEER_LIFT := 1.0  ## excitement added by a cheer (decays like the rest)
const MURMUR_DB := -10.0
const ROAR_DB := -4.0
const SILENT_DB := -80.0
const UNIT_SIZE := 14.0
const MAX_DISTANCE := 160.0
const BOB_BASE := 0.08  ## as redline/crowd.gdshader's default
const BOB_GAIN := 2.5  ## bob height x (1 + this x excitement)
const RATE_BASE := 3.0
const RATE_GAIN := 3.0

var excitement: float = 0.0
var cheers: int = 0
var track_s: float = 0.0  ## where the stand is along the circuit
var _track: Node3D
var _crowd_mat: ShaderMaterial
var _murmur: AudioStreamPlayer3D
var _roar: AudioStreamPlayer3D
var _fx: AudioStreamPlayer3D
var _lift: float = 0.0

static var _loops := SoundCache.new()

func setup(track: Node3D, crowd_mat: ShaderMaterial, s: float) -> void:
	name = "CrowdSound"
	_track = track
	_crowd_mat = crowd_mat
	track_s = s
	_murmur = _player("Murmur", loop_for("murmur"))
	_roar = _player("Roar", loop_for("roar"))
	_fx = _player("Cheer", null)
	_murmur.volume_db = MURMUR_DB
	_roar.volume_db = SILENT_DB
	for loop: AudioStreamPlayer3D in [_murmur, _roar]:
		if loop.is_inside_tree():
			loop.play()
		else:
			loop.autoplay = true  # the track is still being built

func _player(n: String, stream: AudioStream) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = n
	p.bus = "Ambience"
	p.stream = stream
	p.unit_size = UNIT_SIZE
	p.max_distance = MAX_DISTANCE
	p.attenuation_filter_cutoff_hz = Audio.MUFFLE_HZ
	p.attenuation_filter_db = Audio.MUFFLE_DB
	add_child(p)
	return p

func murmuring() -> bool:
	return _murmur != null and _murmur.playing

func bob_height() -> float:
	return float(_crowd_mat.get_shader_parameter("bob_height")) if _crowd_mat != null else BOB_BASE

## The winner crosses the line: a roar from the stand.
func cheer() -> void:
	cheers += 1
	_lift = CHEER_LIFT
	_fx.stream = SfxSynth.get_stream("crowd_cheer")
	_fx.play()

func _process(delta: float) -> void:
	if _track == null:
		return
	var want := 0.0
	for c in _track.get_children():
		var k := c as Kart
		if k == null or k.disabled or k.ghost:
			continue
		var near := clampf(1.0 - k.get_kart_position().distance_to(global_position) / RANGE, 0.0, 1.0)
		want = maxf(want, near * clampf(absf(k.get_speed()) / FAST, 0.0, 1.0))
	_lift = maxf(0.0, _lift - FALL * delta)
	want = minf(1.0, want + _lift)
	excitement = move_toward(excitement, want, (RISE if want > excitement else FALL) * delta)
	_roar.stream_paused = excitement < EngineSound.AUDIBLE  # 1.0.20
	if not _roar.stream_paused:
		_roar.volume_db = ROAR_DB + linear_to_db(excitement)
	if _crowd_mat != null:
		_crowd_mat.set_shader_parameter("bob_height", BOB_BASE * (1.0 + BOB_GAIN * excitement))
		_crowd_mat.set_shader_parameter("bob_rate", RATE_BASE + RATE_GAIN * excitement)

# ---------------------------------------------------------------- synthesis

## A crowd loop: band-passed noise (voices) shaped by syllable-rate swells, seamless (whole cycles in
## the loop, filters run twice round it).
static func loop_for(kind: String) -> AudioStreamWAV:
	if _loops.has(kind):
		return _loops.at(kind)
	var n := int(LOOP_SECONDS * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = rng.randf_range(-1.0, 1.0)
	var lo := TyreSound._band(x, 520.0 if kind == "murmur" else 800.0, 380.0 if kind == "murmur" else 900.0)
	var hi := TyreSound._band(x, 1400.0 if kind == "murmur" else 2200.0, 700.0 if kind == "murmur" else 1600.0)
	# Syllable swells: a few rates that fit whole cycles in the loop, so it joins cleanly.
	var rates: Array[float] = []
	rates.assign([3.0, 4.5, 5.5, 7.0] if kind == "murmur" else [1.5, 2.5, 4.0])
	var phases: Array[float] = []
	for r in rates:
		phases.append(rng.randf() * TAU)
	for i in n:
		var t := float(i) / RATE
		var env := 0.0
		for k in rates.size():
			env += 0.5 + 0.5 * sin(TAU * rates[k] * t + phases[k])
		env /= rates.size()
		x[i] = (lo[i] + hi[i] * 0.6) * (0.55 + 0.45 * env)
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

static func warm_steps() -> Array[Callable]:
	var steps: Array[Callable] = []
	for kind in KINDS:
		steps.append(loop_for.bind(kind))
	return steps
