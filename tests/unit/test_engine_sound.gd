extends TestCase
## 1.0.12: every car has its own engine (data/engines): exhaust pulses per cylinder, a rev range and a
## gearbox whose upshifts drop the revs. Two seamless loops per voice (near idle, high in the range)
## are pitched with the revs and cross-faded, so no per-sample script runs during a race.

func _voices() -> Array[EngineVoice]:
	var out: Array[EngineVoice] = []
	for i in Prefs.GARAGE.CARS.count():
		out.append(EngineSound.voice_for(i))
	return out

func test_every_car_has_its_own_engine() -> void:
	var cars := Prefs.GARAGE.CARS
	assert_eq(cars.engines.size(), cars.count(), "one engine per car")
	var seen := {}
	var own := {}
	for i in cars.count():
		var v := EngineSound.voice_for(i)
		if cars.spec(i).is_empty():
			own[v.resource_path] = true
		assert_true(v != null, "%s has an engine" % cars.ids[i])
		assert_gt(v.redline_rpm, v.idle_rpm * 2.0, "%s: a rev range" % cars.ids[i])
		seen[v.resource_path] = true
	assert_eq(own.size(), cars.built_for_riot().size(), "each car built for RIOT has an engine of its own")
	assert_gt(seen.size(), 11, "and REDLINE's cars (2.1) bring the rest")

func test_revs_stay_between_idle_and_redline_and_top_gear_is_reached() -> void:
	for v in _voices():
		var gear := 1
		for k in 111:  # 0 .. 110 % of top speed
			var s := k / 100.0
			gear = EngineSound.next_gear(s, gear, v)
			var rpm := EngineSound.rpm_at(s, gear, v)
			assert_true(rpm >= v.idle_rpm - 0.5 and rpm <= v.redline_rpm + 0.5, "%s: %.0f rpm at %.2f" % [v.display_name, rpm, s])
		assert_eq(gear, v.gears, "%s: top gear at top speed" % v.display_name)
		assert_near(EngineSound.rpm_at(0.0, 1, v), v.idle_rpm, 1.0, "%s idles at a standstill" % v.display_name)

func test_upshifts_drop_the_revs() -> void:
	for v in _voices():
		var gear := 1
		var ups := 0
		var before := EngineSound.rpm_at(0.0, 1, v)
		for k in 521:  # accelerate 0 .. 104 % in small steps
			var s := k * 0.002
			var g := EngineSound.next_gear(s, gear, v)
			var rpm := EngineSound.rpm_at(s, g, v)
			if g > gear:
				ups += 1
				assert_lt(rpm, before * 0.9, "%s: the revs drop on the shift to %d" % [v.display_name, g])
			gear = g
			before = rpm
		assert_eq(ups, v.gears - 1, "%s: every gear used" % v.display_name)

func test_no_gear_hunting_at_a_steady_speed() -> void:
	for v in _voices():
		var gear := 1
		for k in 105:
			var s := k * 0.01
			gear = EngineSound.next_gear(s, gear, v)
			var changes := 0
			for j in 20:  # hold the speed, wobbling a little (bumps, steering)
				var g := EngineSound.next_gear(s + (0.004 if j % 2 == 0 else -0.004), gear, v)
				changes += 1 if g != gear else 0
				gear = g
			assert_lt(changes, 2.0, "%s hunts gears at %.2f" % [v.display_name, s])

func test_throttle_off_the_line_revs_the_engine() -> void:
	for v in _voices():
		assert_gt(EngineSound.rpm_at(0.0, 1, v, 1.0), v.idle_rpm * 1.3, "%s revs on the throttle" % v.display_name)

func _samples(w: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w.data.size() / 2)
	for i in out.size():
		out[i] = w.data.decode_s16(i * 2) / 32768.0
	return out

func test_loops_are_seamless_and_loud_enough() -> void:
	for v in _voices():
		for layer in 2:
			var w := EngineSound.loop_for(v, layer)
			assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, v.display_name)
			var x := _samples(w)
			assert_eq(w.loop_end, x.size(), "%s: loops over the whole buffer" % v.display_name)
			var peak := 0.0
			var sq := 0.0
			var step := 0.0
			for i in x.size():
				peak = maxf(peak, absf(x[i]))
				sq += x[i] * x[i]
				if i > 0:
					step = maxf(step, absf(x[i] - x[i - 1]))
			assert_lt(peak, 1.0, "%s: no clipping" % v.display_name)
			assert_gt(sqrt(sq / x.size()), 0.08, "%s layer %d: loud enough" % [v.display_name, layer])
			assert_lt(absf(x[0] - x[x.size() - 1]), step + 0.001, "%s layer %d: no click at the seam" % [v.display_name, layer])

## Normalised autocorrelation of the loop at a lag (wrapping round: the loop repeats).
static func _corr(x: PackedFloat32Array, lag: int) -> float:
	var num := 0.0
	var den := 0.0
	for i in x.size():
		num += x[i] * x[(i + lag) % x.size()]
		den += x[i] * x[i]
	return num / den

func test_exhaust_pulses_follow_the_cylinder_count() -> void:
	for v in _voices():
		var x := _samples(EngineSound.loop_for(v, 0))
		var cycle := float(EngineSound.RATE) * 120.0 / EngineSound.loop_rpm(v, 0)  # two crank turns
		assert_gt(_corr(x, roundi(cycle)), 0.5, "%s repeats every engine cycle" % v.display_name)
		if v.uneven == 0.0 and v.rough <= 0.2:
			var firing := roundi(cycle / v.cylinders)
			assert_gt(_corr(x, firing), _corr(x, maxi(1, firing / 2)), "%s pulses once per cylinder" % v.display_name)

func test_engines_warm_up_in_the_menus() -> void:
	EngineSound._loops.clear()
	SfxSynth._cache.clear()
	Audio.warm_sfx()
	var t0 := Time.get_ticks_msec()
	while not Audio.sfx_warm and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	assert_true(Audio.sfx_warm, "warm-up finished")
	for v in _voices():
		for layer in 2:
			assert_true(EngineSound._loops.has(EngineSound.loop_key(v, layer)), "%s built ahead of the race" % v.display_name)
	for n in ["exhaust_pop", "blow_off"]:
		assert_true(SfxSynth.NAMES.has(n) and SfxSynth._cache.has(n), n)

## 1.0.27: the Bulldog's blown V8. A supercharger is driven off the crank by a belt, so its whine climbs
## in step with the revs (a turbo's whistle follows the boost instead). Only voices with one whine.
func test_supercharger_whine_follows_the_revs() -> void:
	var v: EngineVoice = load("res://data/engines/v8_supercharged.tres")
	assert_true(v != null, "the blown V8")
	if v == null:
		return
	assert_gt(v.supercharger, 0.0, "it has a supercharger")
	assert_eq(v.turbo, 0.0, "and no turbo")
	assert_eq(EngineVoice.new().supercharger, 0.0, "no blower unless a voice has one")
	assert_gt(EngineSound.blower_pitch(v.redline_rpm, v), EngineSound.blower_pitch(v.idle_rpm, v) * 4.0, "pitch climbs with the revs")
	assert_near(EngineSound.blower_pitch(4000.0, v) / EngineSound.blower_pitch(2000.0, v), 2.0, 0.001, "in proportion: belt-driven")
	var w := EngineSound.blower_loop()
	assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	var x := _samples(w)
	assert_eq(w.loop_end, x.size(), "loops over the whole buffer")
	var sq := 0.0
	var step := 0.0
	for i in x.size():
		sq += x[i] * x[i]
		if i > 0:
			step = maxf(step, absf(x[i] - x[i - 1]))
	assert_gt(sqrt(sq / x.size()), 0.1, "a proper whine")
	assert_lt(absf(x[0] - x[x.size() - 1]), step + 0.001, "no click at the seam")
	var found := false
	for s: Callable in EngineSound.warm_steps():
		found = found or s.get_method() == "blower_loop"
	assert_true(found, "built in the menu warm-up, not mid-race")
