extends TestCase
## 1.0.19: crashes you feel. Slamming into a barrier or another car crunches, throws sparks, shakes the
## camera and buzzes the phone (harder the faster you hit); scraping along a barrier grinds and sparks.
## Normal driving, drifting and boosting never set it off.

func _init() -> void:
	timeout_s = 300.0

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func _straight(t: RaceTrack) -> float:
	var n := t.path.count()
	for k in range(5, n):
		var ok := true
		for j in range(-6, 7):
			ok = ok and t.path.radius_at(posmod(k + j, n)) > t.track_def.kerb_radius * 3.0
		if ok:
			return t.path.dist_of(k)
	return 20.0

static func _facing(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

func _race(lateral: float, turn: float) -> Array:
	MatchSession.force_audio = true
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var at := _straight(t)
	var i := t.path.index_at(at)
	var right := t.path.right_at(i)
	var dir := t.path.dir_at(at).rotated(Vector3.UP, -turn)  # turn > 0: towards the right-hand barrier
	var me := s.host_add_kart(1, "Me", t.path.pos_at(at) + right * lateral, _facing(dir))
	CombatHarness.script_local_input(s)
	var hud := s.create_presentation(false)
	return [s, t, me, s.juice, hud]

func test_hitting_the_barrier_crunches_and_shakes() -> void:
	var r: Array = await _race(0.0, PI * 0.5)  # facing the barrier from the middle of the road
	var s: MatchSession = r[0]
	var juice: Juice = r[3]
	await _go(s)
	Audio.recent_sfx.clear()
	juice.haptic_calls.clear()
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0), 90)
	assert_gt(float(juice.crashes), 0.0, "the hit was felt")
	assert_true(Audio.recent_sfx.has("crash"), "a crunch (%s)" % str(Audio.recent_sfx))
	assert_false(juice.haptic_calls.is_empty(), "the phone buzzed")
	MatchSession.force_audio = false
	s.queue_free()

func test_driving_and_drifting_are_not_crashes() -> void:
	var r: Array = await _race(-2.0, 0.0)
	var s: MatchSession = r[0]
	var juice: Juice = r[3]
	await _go(s)
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0), 70)  # flat out
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0, 1.0, true), 22)  # drift right...
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0), 8)  # ...release: boost
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0, -1.0, true), 22)  # drift back left
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0), 8)
	await CombatHarness.frames(self, s, r[2], InputFrame.make(-1.0), 40)  # brake hard
	var k := s.karts[r[2]] as Kart
	var t := r[1] as RaceTrack
	assert_gt(t.wall_gap(k.get_kart_position(), t.path.closest(k.get_kart_position())), 1.0, "stayed off the barriers")
	assert_eq(juice.crashes, 0, "no false crashes")
	MatchSession.force_audio = false
	s.queue_free()

func test_scraping_along_the_barrier_grinds() -> void:
	var t0: Array = await _race(0.0, 0.0)
	var half: float = (t0[1] as RaceTrack).track_def.road_width * 0.5 + (t0[1] as RaceTrack).track_def.runoff
	(t0[0] as MatchSession).queue_free()
	await physics_frames(2)
	var r: Array = await _race(half - 1.2, deg_to_rad(6.0))  # close to the barrier, angled a little in
	var s: MatchSession = r[0]
	var tyres := (s.karts[r[2]] as Kart).visual.find_child("Tyres", true, false) as TyreSound
	await _go(s)
	var peak := 0.0
	s.host_set_frame(r[2], InputFrame.make(1.0, 0.15))  # keep leaning on it
	for f in 120:
		await physics_frames(1)
		peak = maxf(peak, tyres.scrape)
	assert_gt(peak, 0.3, "grinding along the barrier (%.2f)" % peak)
	MatchSession.force_audio = false
	s.queue_free()

func test_a_boost_pad_is_not_a_crash() -> void:
	var r: Array = await _race(0.0, 0.0)
	var s: MatchSession = r[0]
	var juice: Juice = r[3]
	var k := s.karts[r[2]] as Kart
	await _go(s)
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0), 30)
	k.apply_boost(2)  # what a boost pad does: a sudden kick forward
	await CombatHarness.frames(self, s, r[2], InputFrame.make(1.0), 20)
	assert_eq(juice.crashes, 0, "speeding up is not a crash")
	MatchSession.force_audio = false
	s.queue_free()
