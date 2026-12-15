extends TestCase
## 1.0.20: lighter on the phone. Engine, tyre and crowd loops that are silent pause (the mixer skips
## them) instead of playing at -80 dB, and other cars' tyres check the road surface less often.
## An 8-car race on the move keeps only the loops you can hear running.

const MAX_ACTIVE := 20  ## of the ~34 loops an 8-car race has

func _init() -> void:
	timeout_s = 300.0

func _active(s: MatchSession) -> Array[int]:
	var active := 0
	var total := 0
	for n in s.find_children("*", "AudioStreamPlayer3D", true, false):
		var p := n as AudioStreamPlayer3D
		var owner_node := p.get_parent()
		if not (owner_node is EngineSound or owner_node is TyreSound or owner_node is CrowdSound):
			continue
		if p.stream is AudioStreamWAV and (p.stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED:
			total += 1
			if p.playing and not p.stream_paused:
				active += 1
	return [active, total]

func test_silent_loops_pause_in_a_full_race() -> void:
	GreyboxArena.force_dressing = true
	MatchSession.force_audio = true
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "race", "bots": 7, "seed": 3, "race_laps": 3}, {})
	var t := s.arena as RaceTrack
	s.host_add_kart(1, "Me", t.path.pos_at(-30.0), t.path.heading_at(-30.0))
	CombatHarness.script_local_input(s)
	while not (s.mode as RaceMode).go:
		await physics_frames(1)
	await physics_frames(240)
	var a := _active(s)
	assert_gt(float(a[1]), 30.0, "an 8-car race has its full set of loops (%d)" % a[1])
	assert_lt(float(a[0]), MAX_ACTIVE + 0.5, "only the audible ones run (%d of %d)" % [a[0], a[1]])
	var engines := 0
	for e in s.find_children("Engine", "EngineSound", true, false):
		engines += 1
		var low := (e as EngineSound).get_node("Low") as AudioStreamPlayer3D
		var high := (e as EngineSound).get_node("High") as AudioStreamPlayer3D
		assert_true((low.playing and not low.stream_paused) or (high.playing and not high.stream_paused), "every engine still runs")
	assert_eq(engines, 8)
	s.queue_free()
	GreyboxArena.force_dressing = false
	MatchSession.force_audio = false

## 1.0.20: your wheels on a kerb tick the phone's vibration lightly (the rumble you hear, felt too).
func test_kerbs_tick_the_vibration() -> void:
	MatchSession.force_audio = true
	for on_kerb: bool in [true, false]:
		var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
		var t := s.arena as RaceTrack
		var half := t.track_def.road_width * 0.5
		var bend: float = t.tight_bend_starts(RaceTrack.MARK_BEND)[0] + 2.0
		var lateral := half - 1.1 if on_kerb else 0.0
		var me := s.host_add_kart(1, "Me", t.path.pos_at(bend) + t.path.right_at(t.path.index_at(bend)) * lateral, t.path.heading_at(bend))
		CombatHarness.script_local_input(s)
		s.create_presentation(false)
		while not (s.mode as RaceMode).go:
			await physics_frames(1)
		s.juice.haptic_calls.clear()
		await CombatHarness.frames(self, s, me, InputFrame.make(0.6), 45)
		if on_kerb:
			assert_true(s.juice.haptic_calls.has(Juice.KERB_TICK_MS), "kerb ticks (%s)" % str(s.juice.haptic_calls))
		else:
			assert_false(s.juice.haptic_calls.has(Juice.KERB_TICK_MS), "nothing mid-road")
		s.queue_free()
		await physics_frames(2)
	MatchSession.force_audio = false
