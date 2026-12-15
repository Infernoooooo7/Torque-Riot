extends TestCase
## 1.0.17: the grandstand crowd can be heard: a murmur that swells into a roar as cars race past (and the
## crowd jumps harder), a cheer when the winner crosses the line, and fireworks over the start gantry.

func _init() -> void:
	timeout_s = 300.0

func _session() -> MatchSession:
	GreyboxArena.force_dressing = true
	MatchSession.force_audio = true
	return CombatHarness.session(self, {"mode": "race", "race_laps": 3})

func _done(s: MatchSession) -> void:
	GreyboxArena.force_dressing = false
	MatchSession.force_audio = false
	s.queue_free()
	await physics_frames(2)

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func test_the_crowd_roars_as_cars_pass_the_stand() -> void:
	var s := _session()
	var t := s.arena as RaceTrack
	var crowd := t.find_child("CrowdSound", true, false) as CrowdSound
	assert_true(crowd != null, "the grandstand has a crowd you can hear")
	assert_true(crowd.murmuring(), "a murmur all race")
	var from := crowd.track_s - 45.0
	var me := s.host_add_kart(1, "Me", t.path.pos_at(from), t.path.heading_at(from))
	CombatHarness.script_local_input(s)
	await _go(s)
	await physics_frames(10)
	assert_lt(crowd.excitement, 0.15, "calm with nobody near (%.2f)" % crowd.excitement)
	s.host_set_frame(me, InputFrame.make(1.0))
	var peak := 0.0
	var bob := 0.0
	for f in 300:
		await physics_frames(1)
		peak = maxf(peak, crowd.excitement)
		bob = maxf(bob, crowd.bob_height())
	assert_gt(peak, 0.4, "roars as you go past (%.2f)" % peak)
	assert_gt(bob, CrowdSound.BOB_BASE * 1.5, "and jumps (%.3f)" % bob)
	await _done(s)

func test_the_winner_gets_a_cheer_and_fireworks() -> void:
	var s := _session()
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	CombatHarness.script_local_input(s)
	s.create_presentation(false)
	var crowd := t.find_child("CrowdSound", true, false) as CrowdSound
	var fw := t.find_child("Fireworks", true, false) as Fireworks
	assert_true(fw != null, "fireworks wait on the gantry")
	assert_eq(fw.bursts, 0, "none before the finish")
	s.emit_event("race_finish", [me, 1, 60.0])
	await physics_frames(150)
	assert_gt(float(fw.bursts), 2.0, "fireworks over the line (%d)" % fw.bursts)
	assert_gt(float(crowd.cheers), 0.0, "the crowd cheers the winner")
	var after := fw.bursts
	s.emit_event("race_finish", [me + 1, 2, 61.0])  # second place: no second show
	await physics_frames(200)
	assert_lt(float(fw.bursts), float(after) + float(Fireworks.SHOW) + 1.0, "one show, for the winner")
	await _done(s)

func test_crowd_sounds_are_built_in_the_warm_up() -> void:
	for kind in CrowdSound.KINDS:
		var w := CrowdSound.loop_for(kind)
		assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, kind)
	for n in ["crowd_cheer", "firework"]:
		assert_true(SfxSynth.NAMES.has(n), n)
	CrowdSound._loops.clear()
	for st: Callable in CrowdSound.warm_steps():
		st.call()
	for kind in CrowdSound.KINDS:
		assert_true(CrowdSound._loops.has(kind), "%s built by the menu warm-up" % kind)
