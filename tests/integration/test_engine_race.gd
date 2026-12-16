extends TestCase
## 1.0.12: in a race every car is heard, not only yours. Opponents' engines are positional and
## doppler-shifted as they pass; each engine revs through its own gearbox; lifting off at high revs
## pops a crackly exhaust; a turbo car's blow-off valve sighs when you lift.

func _init() -> void:
	timeout_s = 300.0

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func _engine(s: MatchSession, kart_id: int) -> EngineSound:
	return (s.karts[kart_id] as Kart).visual.find_child("Engine", true, false) as EngineSound

func test_every_car_in_a_race_has_its_own_engine() -> void:
	MatchSession.force_audio = true
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(20.0)
	var rival := CombatHarness.kart(s, t.path.pos_at(30.0), h, "Rival")
	var me := s.host_add_kart(1, "Me", t.path.pos_at(20.0), h)
	CombatHarness.script_local_input(s)
	var mine := _engine(s, me)
	var theirs := _engine(s, rival)
	assert_true(mine != null and theirs != null, "both cars have an engine")
	assert_true(mine.local and not theirs.local, "yours and theirs")
	for e: EngineSound in [mine, theirs]:
		var car := (e.kart as Kart).visual.car_index
		assert_eq(e.voice, EngineSound.voice_for(car), "the engine of car %d" % car)
	assert_ne(mine.voice, theirs.voice, "different cars sound different")
	assert_eq(theirs.doppler(), AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP, "opponents doppler-shift as they pass")
	assert_eq(mine.doppler(), AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED, "your own engine rides with the camera")
	MatchSession.force_audio = false
	s.queue_free()

func test_revs_climb_through_the_gears_and_lifting_off_pops_and_sighs() -> void:
	MatchSession.force_audio = true
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(20.0)
	var me := s.host_add_kart(1, "Me", t.path.pos_at(20.0), h)
	CombatHarness.script_local_input(s)
	var e := _engine(s, me)
	e.set_voice(load("res://data/engines/i4_turbo.tres"))  # crackle + the big blow-off valve
	e.seed_rng(7)
	await _go(s)
	var idle := e.rpm
	s.host_set_frame(me, InputFrame.make(1.0))
	await physics_frames(150)
	assert_gt(float(e.gear), 2.0, "shifted up (gear %d)" % e.gear)
	assert_gt(float(e.upshifts), 1.0, "upshifts heard")
	assert_gt(e.rpm, idle * 2.0, "revs up (%.0f rpm)" % e.rpm)
	assert_gt(e.boost, 0.5, "the turbo spooled up (%.2f)" % e.boost)
	s.host_set_frame(me, InputFrame.make(0.0))
	await physics_frames(60)
	assert_gt(float(e.pops), 0.0, "exhaust pops on lift-off")
	assert_eq(e.blowoffs, 1, "one blow-off sigh")
	assert_lt(e.load, 0.2, "off the throttle")
	MatchSession.force_audio = false
	s.queue_free()

## 1.0.27: the Bulldog's supercharger whines over the engine, its pitch locked to the revs (belt-driven),
## louder the harder and higher you rev it. Cars without one have no whine.
func test_a_supercharger_whines_with_the_revs() -> void:
	MatchSession.force_audio = true
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(20.0)
	var me := s.host_add_kart(1, "Me", t.path.pos_at(20.0), h)
	CombatHarness.script_local_input(s)
	var e := _engine(s, me)
	var blower := e.get_node_or_null("Blower") as AudioStreamPlayer3D
	assert_true(blower != null, "an engine has a blower channel")
	if blower == null:
		MatchSession.force_audio = false
		s.queue_free()
		return
	e.set_voice(load("res://data/engines/v8_crossplane.tres"))
	await _go(s)
	s.host_set_frame(me, InputFrame.make(1.0))
	await physics_frames(60)
	assert_false(blower.playing and not blower.stream_paused, "no whine from a plain V8")
	assert_eq(e.whine, 0.0)
	e.set_voice(load("res://data/engines/v8_supercharged.tres"))
	s.host_set_frame(me, InputFrame.make(0.0))
	await physics_frames(30)
	var coasting := e.whine
	s.host_set_frame(me, InputFrame.make(1.0))
	await physics_frames(60)
	assert_true(blower.playing and not blower.stream_paused, "the blower whines under power")
	assert_gt(e.whine, coasting, "louder on the throttle (%.2f vs %.2f coasting)" % [e.whine, coasting])
	assert_near(blower.pitch_scale, EngineSound.blower_pitch(e.rpm, e.voice), 0.001, "its pitch is the revs'")
	assert_gt(blower.pitch_scale, EngineSound.blower_pitch(e.voice.idle_rpm, e.voice) * 2.0, "well above its idle pitch")
	MatchSession.force_audio = false
	s.queue_free()

func test_the_garage_lets_you_hear_each_engine() -> void:
	var before := int(Prefs.get_value("profile", "car"))
	var gs: Control = load("res://src/ui/garage.tscn").instantiate()
	add_child(gs)
	await get_tree().process_frame
	var cars := gs.find_child("Car", true, false) as OptionButton
	var tag := gs.find_child("Tagline", true, false) as Label
	assert_true(gs.find_child("HearEngine", true, false) is Button, "a Hear engine button")
	cars.item_selected.emit(3)
	var v := EngineSound.voice_for(3)
	assert_true(tag.text.contains(v.display_name), "the tagline names the engine (%s)" % tag.text)
	var rev := EngineSound.rev_clip(v)
	var playing := false
	for p: AudioStreamPlayer in Audio._pool2d:
		playing = playing or (p.playing and p.stream == rev)
	assert_true(playing, "picking a car revs its engine")
	assert_gt(rev.get_length(), 1.0, "a blip, not a click")
	Prefs.set_value("profile", "car", before)
	gs.queue_free()
