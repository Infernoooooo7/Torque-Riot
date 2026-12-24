class_name RedlineSirens
extends Node3D
## The two nearest patrol cars, heard: a long wail from far away, a quick yelp close behind you, rising
## as they come and falling as they go (Blue Lights).

const VOICES := 2
const REACH := 260.0
const UNIT_SIZE := 14.0
const YELP_M := 45.0  ## nearer than this it's the quick one...
const WAIL_M := 60.0  ## ...until further than this
const SOUND := 343.0  ## m/s
const FAR := 1.0e6
const DETUNE := 0.035

var session: MatchSession
var fx: RedlineFx
var heard: int = 0  ## how many now (tests)
var _voices: Array[AudioStreamPlayer3D] = []
var _yelps: Array[bool] = []

func setup(p_session: MatchSession, p_fx: RedlineFx, enabled: bool) -> void:
	name = "Sirens"
	session = p_session
	fx = p_fx
	if not enabled:
		return
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = RedlineSound.BUS
		p.unit_size = UNIT_SIZE
		p.max_distance = REACH
		p.volume_db = fx.TUNING.siren_db
		p.attenuation_filter_cutoff_hz = Audio.MUFFLE_HZ
		p.attenuation_filter_db = Audio.MUFFLE_DB
		add_child(p)
		_voices.append(p)
		_yelps.append(false)

func _process(_delta: float) -> void:
	var mode := session.mode as RedlineBlueLights
	var me := fx.my_car()
	if mode == null or me == null:
		return
	var at := me.last_xform.origin
	var first := -1
	var second := -1
	var d1 := FAR
	var d2 := FAR
	for id: int in mode.units():
		var c := fx.cars.get(id) as RedlineCarFx
		if c == null or c.car.disabled or mode.over:
			continue
		var d := c.last_xform.origin.distance_to(at)
		if d < d1:
			second = first
			d2 = d1
			first = id
			d1 = d
		elif d < d2:
			second = id
			d2 = d
	heard = int(d1 < REACH) + int(d2 < REACH)
	for i in _voices.size():
		_voice(i, [first, second][i], [d1, d2][i], me)

func _voice(i: int, id: int, d: float, me: RedlineCarFx) -> void:
	var p := _voices[i]
	if d >= REACH:
		p.stream_paused = true
		return
	_yelps[i] = d < (WAIL_M if _yelps[i] else YELP_M)
	var clip := RedlineSoundBank.clip("yelp" if _yelps[i] and i == 0 else "siren")
	if clip == null:
		return
	if p.stream != clip:
		p.stream = clip
		p.play()
	p.stream_paused = false
	var c := fx.cars[id] as RedlineCarFx
	p.global_position = c.last_xform.origin
	var way := (me.last_xform.origin - c.last_xform.origin) / maxf(d, 1.0)
	var coming := (c.car.get_velocity() - me.car.get_velocity()).dot(way)
	p.pitch_scale = clampf(1.0 + coming / SOUND, 0.85, 1.2) * (1.0 + DETUNE * i)
