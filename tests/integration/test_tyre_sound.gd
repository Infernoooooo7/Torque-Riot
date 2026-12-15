extends TestCase
## 1.0.13: tyres you can hear. They squeal when the car slides or drifts (not on a straight run), rumble
## over the kerbs in the bends, crunch on the run-off past the road edge, and hiss on a wet road
## (rain weather on the maps where it rains, not in a sandstorm or a blizzard).

func _init() -> void:
	timeout_s = 300.0

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func _tyres(s: MatchSession, kart_id: int) -> TyreSound:
	return (s.karts[kart_id] as Kart).visual.find_child("Tyres", true, false) as TyreSound

func _session(extra: Dictionary = {}) -> MatchSession:
	MatchSession.force_audio = true
	var settings := {"mode": "race", "race_laps": 3}
	settings.merge(extra, true)
	return CombatHarness.session(self, settings)

## Track position `lateral` metres right of the centreline at arc length s.
func _at(t: RaceTrack, s: float, lateral: float) -> Vector3:
	return t.path.pos_at(s) + t.path.right_at(t.path.index_at(s)) * lateral

func test_surfaces_of_a_circuit() -> void:
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/riot_ring.tres")
	add_child(t)
	await get_tree().process_frame
	var half := t.track_def.road_width * 0.5
	var bend: float = t.tight_bend_starts(RaceTrack.MARK_BEND)[0] + 6.0
	var i := t.path.index_at(bend)
	assert_eq(t.surface_at(_at(t, bend, 0.0), i), RaceTrack.SURFACE_ROAD, "the middle of the road")
	assert_eq(t.surface_at(_at(t, bend, half - 0.4), i), RaceTrack.SURFACE_KERB, "the kerb in a bend")
	assert_eq(t.surface_at(_at(t, bend, -(half - 0.4)), i), RaceTrack.SURFACE_KERB, "both sides")
	assert_eq(t.surface_at(_at(t, bend, half + 0.5), i), RaceTrack.SURFACE_OFF, "past the road edge")
	var straight := -1.0
	var n := t.path.count()
	for k in n:
		if t.path.radius_at(k) > t.track_def.kerb_radius * 3.0 and t.path.radius_at(posmod(k + 1, n)) > t.track_def.kerb_radius * 3.0 \
				and t.path.radius_at(posmod(k - 1, n)) > t.track_def.kerb_radius * 3.0:
			straight = t.path.dist_of(k)
			break
	assert_gt(straight, -1.0, "the circuit has a straight")
	var j := t.path.index_at(straight)
	assert_eq(t.surface_at(_at(t, straight, half - 0.4), j), RaceTrack.SURFACE_ROAD, "no kerbs on a straight")
	t.queue_free()

func test_tyres_squeal_in_a_drift_not_on_a_straight_run() -> void:
	var s := _session()
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.path.pos_at(20.0), t.path.heading_at(20.0))
	CombatHarness.script_local_input(s)
	var ty := _tyres(s, me)
	assert_true(ty != null, "the car has tyre sounds")
	await _go(s)
	s.host_set_frame(me, InputFrame.make(1.0))
	var loudest := 0.0
	for f in 60:
		await physics_frames(1)
		loudest = maxf(loudest, ty.squeal)
	assert_lt(loudest, 0.15, "quiet on a straight run (%.2f)" % loudest)
	s.host_set_frame(me, InputFrame.make(1.0, 1.0, true))
	await physics_frames(40)
	assert_true((s.karts[me] as Kart).is_drifting(), "drifting")
	assert_gt(ty.squeal, 0.5, "squealing in the drift (%.2f)" % ty.squeal)
	MatchSession.force_audio = false
	s.queue_free()

func test_kerbs_rumble_and_the_run_off_crunches() -> void:
	var s := _session()
	var t := s.arena as RaceTrack
	var half := t.track_def.road_width * 0.5
	var bend: float = t.tight_bend_starts(RaceTrack.MARK_BEND)[0] + 2.0
	var h := t.path.heading_at(bend)
	var on_kerb := CombatHarness.kart(s, _at(t, bend, half - 1.1), h, "Kerb")  # outer wheels on the kerb
	var on_road := CombatHarness.kart(s, _at(t, bend, 0.0), h, "Middle")
	var off := CombatHarness.kart(s, _at(t, 25.0, half + 0.1), t.path.heading_at(25.0), "Runoff")
	await _go(s)
	var levels := {}
	for id: int in [on_kerb, on_road, off]:
		s.host_set_frame(id, InputFrame.make(0.6))
		levels[id] = Vector2.ZERO
	for f in 45:
		await physics_frames(1)
		for id: int in [on_kerb, on_road, off]:
			var ty := _tyres(s, id)
			levels[id] = Vector2(maxf((levels[id] as Vector2).x, ty.rumble), maxf((levels[id] as Vector2).y, ty.crunch))
	assert_gt((levels[on_kerb] as Vector2).x, 0.3, "kerb rumble (%s)" % str(levels[on_kerb]))
	assert_lt((levels[on_road] as Vector2).x, 0.05, "no rumble mid-road (%s)" % str(levels[on_road]))
	assert_lt((levels[on_road] as Vector2).y, 0.05, "no crunch mid-road")
	assert_gt((levels[off] as Vector2).y, 0.3, "the run-off crunches (%s)" % str(levels[off]))
	MatchSession.force_audio = false
	s.queue_free()

func test_wet_roads_hiss_only_where_it_rains() -> void:
	for case: Array in [["harbor", "storm", true], ["harbor", "clear", false], ["desert", "storm", false]]:
		var s := _session({"map": case[0], "weather": case[1]})
		var t := s.arena as RaceTrack
		var me := s.host_add_kart(1, "Me", t.path.pos_at(20.0), t.path.heading_at(20.0))
		CombatHarness.script_local_input(s)
		var ty := _tyres(s, me)
		await _go(s)
		s.host_set_frame(me, InputFrame.make(1.0))
		await physics_frames(90)
		if case[2]:
			assert_gt(ty.hiss, 0.4, "%s %s: tyres hiss on the wet road (%.2f)" % [case[0], case[1], ty.hiss])
		else:
			assert_lt(ty.hiss, 0.01, "%s %s: no hiss (%.2f)" % [case[0], case[1], ty.hiss])
		MatchSession.force_audio = false
		s.queue_free()
		await physics_frames(2)

func test_tyre_loops_are_seamless_and_warmed_up() -> void:
	for kind in TyreSound.KINDS:
		var w := TyreSound.loop_for(kind)
		assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, kind)
		var x := EngineSound._floats(w)
		var step := 0.0
		var peak := 0.0
		for i in range(1, x.size()):
			step = maxf(step, absf(x[i] - x[i - 1]))
			peak = maxf(peak, absf(x[i]))
		assert_lt(peak, 1.0, "%s: no clipping" % kind)
		assert_gt(peak, 0.3, "%s: audible" % kind)
		assert_lt(absf(x[0] - x[x.size() - 1]), step + 0.001, "%s: no click at the seam" % kind)
	TyreSound._loops.clear()
	Audio.warm_sfx()
	var t0 := Time.get_ticks_msec()
	while not Audio.sfx_warm and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	for kind in TyreSound.KINDS:
		assert_true(TyreSound._loops.has(kind), "%s built in the menu warm-up" % kind)
