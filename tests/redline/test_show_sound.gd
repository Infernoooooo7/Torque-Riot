extends TestCase
## REDLINE-SHOW-SOUND: clips are clean (no clipping, no silence, no DC, seamless), the engine follows
## revs and load, the music's layers follow the race. Measured, not listened to.

func before_each() -> void:
	timeout_s = 55.0

func _floats(w: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var data := w.data  # once: the getter copies the whole clip
	out.resize(data.size() / 2)
	for i in out.size():
		out[i] = data.decode_s16(i * 2) / 32768.0
	return out

## Strength of one frequency (Goertzel), 0..1-ish.
func _tone(x: PackedFloat32Array, hz: float, rate: float) -> float:
	var n := mini(x.size(), 16000)
	var k := 2.0 * cos(TAU * hz / rate)
	var a := 0.0
	var b := 0.0
	for i in n:
		var y := x[i] + k * a - b
		b = a
		a = y
	return sqrt(maxf(0.0, a * a + b * b - k * a * b)) * 2.0 / n

func _check(name_text: String, w: AudioStreamWAV) -> void:
	var x := _floats(w)
	var peak := 0.0
	var sum := 0.0
	var energy := 0.0
	for y in x:
		peak = maxf(peak, absf(y))
		sum += y
		energy += y * y
	assert_lt(peak, 0.99, "%s: no clipping" % name_text)
	assert_gt(peak, 0.3, "%s: not silent" % name_text)
	assert_gt(sqrt(energy / x.size()), 0.02, "%s: carries energy" % name_text)
	assert_lt(absf(sum / x.size()), 0.05, "%s: no DC" % name_text)
	if w.loop_mode == AudioStreamWAV.LOOP_FORWARD and not w.stereo:
		var step := 0.0
		for i in range(1, x.size()):
			step = maxf(step, absf(x[i] - x[i - 1]))
		assert_lt(absf(x[0] - x[x.size() - 1]), step * 1.2 + 0.01, "%s: seamless loop" % name_text)

func test_every_effect_clip_is_clean() -> void:
	for kind in RedlineSynth.CLIPS:
		_check(kind, RedlineSynth.clip(kind))

func test_engine_loops_sing_at_the_firing_rate() -> void:
	for id: String in ["i4_turbo", "v8_crossplane", "v10_formula", "v6_hybrid", "v8_mega_tt", "electric"]:
		var v: EngineVoice = load("res://data/engines/%s.tres" % id)
		for layer: String in ["low", "high"]:
			var w := RedlineSynth.engine(v, layer)
			_check(id + " " + layer, w)
			var fire := EngineSound.firing_hz(RedlineSynth.layer_rpm(v, layer), v)
			var x := _floats(w)
			var on := 0.0
			for h: float in [0.5, 1.0, 2.0, 3.0]:
				on = maxf(on, _tone(x, fire * h, RedlineSynth.RATE))
			assert_gt(on, _tone(x, fire * 1.37, RedlineSynth.RATE) * 3.0, "%s %s: pitched on its firing order" % [id, layer])

func test_engine_layers_cross_fade_with_revs_and_load() -> void:
	var g := PackedFloat32Array([0, 0, 0, 0])
	RedlineEngineSound.layer_gains(0.05, 1.0, g)
	assert_true(g[0] > 0.95 and g[2] < 0.01, "idle: the low loop")
	RedlineEngineSound.layer_gains(0.95, 1.0, g)
	assert_true(g[2] > 0.95 and g[0] < 0.01, "redline: the high loop")
	RedlineEngineSound.layer_gains(0.6, 0.0, g)
	assert_gt(g[3], maxf(g[1], g[2]), "off the gas: the coast loop")

func test_engine_follows_the_car() -> void:
	MatchSession.force_audio = true
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 0, "seed": 7, "map": "harbor"}, {1: {"name": "T"}})
	s.set_physics_process(false)
	var e := s.karts[0].visual.get_node("Engine") as RedlineEngineSound
	assert_true(e != null, "the car's own engine")
	RedlineSoundBank.finish_all()
	e.set_process(false)
	e.drive.gear = 2
	e.drive.load = 1.0
	e.drive.rpm = 0.45
	e._last_gear = 2
	e.step(0.016)
	assert_true(e.ready_to_play(), "loops are in")
	var pitch := e._loops3[1].pitch_scale
	assert_near(pitch, 1.0, 0.03, "mid loop at its own revs")
	e.drive.rpm = 0.6
	e.step(0.016)
	assert_gt(e._loops3[1].pitch_scale, pitch * 1.1, "more revs, higher pitch")
	var loud := e._loops3[1].volume_db
	e.drive.gear = 3
	e.step(0.016)
	assert_eq(e.upshifts, 1)
	assert_lt(e._loops3[1].volume_db, loud - 8.0, "ignition cut on the shift")
	await physics_frames(3)
	e.step(0.016)
	assert_true(e._loops3[0].stream_paused, "the loop nobody hears is paused")
	MatchSession.force_audio = false
	s.queue_free()

func test_wind_and_nitro_follow_the_car() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 1, "seed": 7, "map": "harbor"}, {1: {"name": "T"}})
	s.create_presentation(false)
	s.set_physics_process(false)
	var fx := s.redline_fx
	var c := fx.my_car()
	c.drive.kmh = 100.0
	c.drive.speed = 100.0 / 3.6
	for i in 60:
		fx.sound.want(c, 1.0 / 60.0)
	var slow: float = fx.sound.levels["wind"]
	c.drive.kmh = 300.0
	c.burn = 1.0
	for i in 60:
		fx.sound.want(c, 1.0 / 60.0)
	assert_gt(fx.sound.levels["wind"], slow * 4.0, "wind rises steeply")
	assert_gt(fx.sound.levels["nitro_loop"], 0.95)
	s.queue_free()

func test_passing_a_car_whooshes_once() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 1, "seed": 7, "map": "harbor"}, {1: {"name": "T"}})
	s.create_presentation(false)
	s.set_physics_process(false)
	var fx := s.redline_fx
	var me := fx.my_car()
	var other: RedlineCarFx = fx.cars[1]
	me.car.ball.linear_velocity = Vector3(0, 0, -60)
	me.last_xform = Transform3D.IDENTITY
	for i in 40:
		other.last_xform = Transform3D(Basis.IDENTITY, Vector3(3, 0, -10 + i * 0.5))
		fx.sound._passes(me, 1.0 / 60.0)
	assert_eq(fx.sound.whooshes, 1)
	s.queue_free()

func test_music_layers_follow_the_race() -> void:
	var t := RedlineFx.TUNING
	var m := PackedFloat32Array([0, 0, 0, 0])
	RedlineMusic.mix_for(false, INF, 0.0, false, false, t, m)
	assert_true(m[0] > 0.5 and m[1] == 0.0, "the grid: cruise alone")
	RedlineMusic.mix_for(true, INF, 0.0, false, false, t, m)
	var alone := m[1]
	RedlineMusic.mix_for(true, 0.4, 0.0, false, false, t, m)
	assert_gt(m[1], alone, "someone close: the chase comes up")
	RedlineMusic.mix_for(true, 0.4, 1.0, false, false, t, m)
	assert_eq(m[2], 1.0, "nitro layer")
	RedlineMusic.mix_for(true, INF, 0.0, true, false, t, m)
	assert_eq(m[3], 1.0, "final lap: the lead")
	RedlineMusic.mix_for(true, 0.1, 1.0, true, true, t, m)
	assert_true(m[1] + m[2] + m[3] == 0.0, "finished: it calms down")

func test_music_is_clean_and_the_stack_does_not_clip() -> void:
	RedlineMusic.request()
	RedlineSoundBank.finish_all()
	var total := 0.0
	for layer in RedlineScore.LAYERS:
		var w := RedlineSoundBank.clip("music/" + layer)
		var bytes := w.data
		assert_eq(bytes.size(), RedlineScore.LENGTH * 4, "%s: every layer is exactly as long" % layer)
		var peak := 0.0
		for i in range(0, bytes.size() / 2, 7):
			peak = maxf(peak, absf(bytes.decode_s16(i * 2) / 32768.0))
		assert_lt(peak, 0.7, "%s peak" % layer)
		assert_gt(peak, 0.25, "%s peak" % layer)
	var data: Array[PackedByteArray] = []
	for layer in RedlineScore.LAYERS:
		data.append(RedlineSoundBank.clip("music/" + layer).data)
	for i in range(0, RedlineScore.LENGTH * 2, 5):
		var v := 0.0
		for d in data:
			v += d.decode_s16(i * 2) / 32768.0
		total = maxf(total, absf(v))
	assert_lt(total * db_to_linear(RedlineFx.TUNING.music_db), 1.0, "all four at once stay under full scale")
	print("music stack peak %.2f before %.0f dB" % [total, RedlineFx.TUNING.music_db])
