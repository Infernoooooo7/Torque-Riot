class_name RedlineEngineSound
extends EngineSound
## A full-size REDLINE engine: the car's own voice (spec.engine_voice) driven by its real revs and gear.
## Three loaded layers across the rev range and one off the throttle, cross-faded; ignition cut and clunk
## on every shift, a blip on the way down, the limiter's stutter, turbo spool and blow-off, supercharger
## whine and overrun crackle. The loops are made on worker threads (RedlineSoundBank); until they are
## ready the engine is simply silent. Loops you can't hear are paused, so they cost nothing.

const BUS := &"RedlineCars"  ## RedlineSound makes it: it carries the tunnel reverb into SFX
const TUNING: RedlineShowTuning = preload("res://data/redline/show.tres")
const LOADED: Array[String] = ["low", "mid", "high"]
const REACH := 130.0  ## m a rival is heard
const REACH_UNIT := 9.0
const CUT_S := 0.075  ## s of ignition cut on an upshift
const CUT_DB := -14.0
const BLIP := 0.1  ## pitch kick of a downshift blip
const BLIP_FALL := 0.55  ## /s
const LIMIT_AT := 0.985
const LIMIT_HZ := 17.0
const LIMIT_DB := -9.0
const COAST_DB := -3.0
const OPEN_DB := 3.0  ## full throttle over a trailing one

var drive := RedlineDriveState.new()
var shifts: int = 0
var gains := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  ## low, mid, high, coast: what is mixed now
var _loops3: Array[AudioStreamPlayer3D] = []
var _rpms := PackedFloat32Array()
var _got_loops: bool = false
var _blip: float = 0.0
var _limit_t: float = 0.0
var _last_gear: int = 1

## The clips a car needs; ask for them as early as possible.
static func request(v: EngineVoice) -> void:
	for layer in RedlineSynth.LAYERS:
		RedlineSoundBank.ask(_key(v, layer), RedlineSynth.engine.bind(v, layer))

static func _key(v: EngineVoice, layer: String) -> String:
	return "engine/%s/%s" % [v.resource_path.get_file().get_basename(), layer]

func setup(p_kart: Kart, p_voice: EngineVoice, p_local: bool) -> void:
	kart = p_kart
	voice = p_voice
	local = p_local
	_rng.randomize()
	RedlineSound.ensure_bus()
	drive.setup(kart)
	rpm = voice.idle_rpm
	request(voice)
	for layer in RedlineSynth.LAYERS:
		_loops3.append(_voice_player(layer.capitalize()))
		_rpms.append(RedlineSynth.layer_rpm(voice, layer))
	_turbo = _voice_player("Turbo")
	_blower = _voice_player("Blower")
	_fx = _voice_player("Fx")
	_fx.max_polyphony = 3

func _voice_player(n: String) -> AudioStreamPlayer3D:
	var p := _player(n)
	p.bus = BUS
	p.unit_size = REACH_UNIT
	p.max_distance = REACH
	p.volume_db = SILENT_DB
	return p

func ready_to_play() -> bool:
	return _got_loops

func _collect() -> void:
	for i in RedlineSynth.LAYERS.size():
		if RedlineSoundBank.clip(_key(voice, RedlineSynth.LAYERS[i])) == null:
			return
	for i in RedlineSynth.LAYERS.size():
		var p := _loops3[i]
		p.stream = RedlineSoundBank.clip(_key(voice, RedlineSynth.LAYERS[i]))
		p.play()
		p.stream_paused = true
	if voice.turbo > 0.0:
		_turbo.stream = turbo_loop()
		_turbo.play()
	if voice.supercharger > 0.0:
		_blower.stream = blower_loop()
		_blower.play()
	_turbo.stream_paused = true
	_blower.stream_paused = true
	_got_loops = true

func _process(delta: float) -> void:
	if voice == null or not is_instance_valid(kart):
		return
	drive.update(delta)
	step(delta)

## One frame from `drive` (tests set it directly).
func step(delta: float) -> void:
	if not _got_loops:
		_collect()
	load = drive.load
	rpm = lerpf(voice.idle_rpm, voice.redline_rpm, clampf(drive.rpm, 0.0, 1.05))
	gear = drive.gear
	if gear != _last_gear:
		if gear > _last_gear and _last_gear > 0:
			_shift_up()
		elif gear < _last_gear and gear > 0:
			_blip = BLIP
		if _last_gear > 0:
			shifts += 1
		_last_gear = gear
	_cut = maxf(0.0, _cut - delta)
	_blip = maxf(0.0, _blip - BLIP_FALL * delta)
	_update_turbo_and_pops(delta, load if kart.remote else drive.throttle)
	_mix(kart.ghost or kart.disabled)
	_limit_t = _limit_t + delta if drive.rpm >= LIMIT_AT and load > 0.6 else 0.0

func _shift_up() -> void:
	upshifts += 1
	_cut = CUT_S
	if voice.crackle >= SHIFT_POP_CRACKLE:
		_pop()
	elif local:
		var c := RedlineSoundBank.clip("clunk")
		if c != null:
			_fx.stream = c
			_fx.pitch_scale = _rng.randf_range(0.92, 1.08)
			_fx.volume_db = -8.0
			_fx.play()

## Equal-power gains of low, mid, high and coast for a rev share and load, written into `out`.
static func layer_gains(revs: float, p_load: float, out: PackedFloat32Array) -> void:
	var lo := float(RedlineSynth.LAYER_AT["low"])
	var mid := float(RedlineSynth.LAYER_AT["mid"])
	var hi := float(RedlineSynth.LAYER_AT["high"])
	var a := clampf((revs - lo) / (mid - lo), 0.0, 1.0)
	var b := clampf((revs - mid) / (hi - mid), 0.0, 1.0)
	var on := sin(clampf(0.12 + 0.88 * p_load, 0.0, 1.0) * PI * 0.5)
	var off := cos(clampf(p_load, 0.0, 1.0) * PI * 0.5)
	out[0] = cos(a * PI * 0.5) * on
	out[1] = sin(a * PI * 0.5) * cos(b * PI * 0.5) * on
	out[2] = sin(b * PI * 0.5) * on
	out[3] = off

func _mix(silent: bool) -> void:
	if silent or not _got_loops:
		for p in _loops3:
			p.stream_paused = true
		_turbo.stream_paused = true
		_blower.stream_paused = true
		return
	layer_gains(drive.rpm, load, gains)
	var base := voice.volume_db + (TUNING.engine_db if local else TUNING.rival_engine_db) + OPEN_DB * load
	if _cut > 0.0:
		base += CUT_DB
	elif _limit_t > 0.0 and fposmod(_limit_t * LIMIT_HZ, 1.0) > 0.5:
		base += LIMIT_DB
	for i in _loops3.size():
		var p := _loops3[i]
		var off := gains[i] < AUDIBLE * 2.0
		p.stream_paused = off
		if off:
			continue
		p.pitch_scale = clampf(rpm / _rpms[i] * (1.0 + _blip), 0.15, 6.0)
		p.volume_db = base + linear_to_db(gains[i]) + (COAST_DB if i == 3 else 0.0)
	var side := 0.0 if local else TUNING.rival_engine_db
	if voice.turbo > 0.0:
		_turbo.stream_paused = voice.turbo * boost < AUDIBLE
		_turbo.pitch_scale = 0.45 + boost * 0.75
		_turbo.volume_db = TUNING.turbo_db + linear_to_db(maxf(voice.turbo * boost, 0.001)) + side
	if voice.supercharger > 0.0:
		var revs := clampf(drive.rpm, 0.0, 1.0)
		whine = voice.supercharger * revs * revs * lerpf(BLOWER_OFF_LOAD, 1.0, load)
		_blower.stream_paused = whine < AUDIBLE
		_blower.pitch_scale = maxf(0.1, blower_pitch(rpm, voice))
		_blower.volume_db = TUNING.turbo_db + linear_to_db(maxf(whine, 0.001)) + side
