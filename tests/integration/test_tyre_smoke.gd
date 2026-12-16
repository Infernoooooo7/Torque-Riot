extends TestCase
## 1.0.23: tyre smoke. Drifting, sliding sideways or spinning the wheels at the start makes the rear tyres
## smoke (on dusty and snowy maps the cloud takes the ground's colour). A straight run doesn't, and the
## smoke stops drawing once it has cleared.

func _init() -> void:
	timeout_s = 300.0

func _race(map: String, lateral_s: float = 20.0) -> Array:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3, "map": map})
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.path.pos_at(lateral_s), t.path.heading_at(lateral_s))
	CombatHarness.script_local_input(s)
	s.create_presentation(false)
	return [s, t, me]

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func _smoke(s: MatchSession, id: int) -> CPUParticles3D:
	return (s.karts[id] as Kart).get_node_or_null("TyreSmoke") as CPUParticles3D

func test_drifts_smoke_and_straight_runs_dont() -> void:
	var r: Array = _race("harbor")
	var s: MatchSession = r[0]
	var me: int = r[2]
	await _go(s)
	var smoked := false
	for f in 60:
		await CombatHarness.frames(self, s, me, InputFrame.make(1.0), 1)
		var p := _smoke(s, me)
		smoked = smoked or (p != null and p.emitting)
	assert_false(smoked, "no smoke on a straight run")
	await CombatHarness.frames(self, s, me, InputFrame.make(1.0, 1.0, true), 25)
	var p2 := _smoke(s, me)
	assert_true(p2 != null and p2.emitting and p2.visible, "the tyres smoke in a drift")
	assert_eq(p2.color, Juice.TYRE_SMOKE_COLOR, "white-grey tyre smoke on asphalt")
	await CombatHarness.frames(self, s, me, InputFrame.make(0.0), 20)
	assert_false(p2.emitting, "stops when the drift ends")
	var quiet := 0  # frames since the tyres last smoked (a slide into the barrier smokes too)
	for f in 300:
		await physics_frames(1)
		quiet = 0 if s.juice.smoke_wanted(me) else quiet + 1
		if quiet > int((p2.lifetime + Juice.SMOKE_HIDE_AFTER) * 60.0) + 5:
			break
	assert_false(p2.visible, "and stops drawing once it has cleared")
	s.queue_free()

func test_wheelspin_smokes_on_the_spot() -> void:
	var r: Array = _race("harbor")
	var s: MatchSession = r[0]
	var me: int = r[2]
	var race := s.mode as RaceMode
	while race.countdown_left > race.def.race_countdown - 0.5:
		await physics_frames(1)
	s.host_set_frame(me, InputFrame.make(1.0))  # far too early
	await _go(s)
	await physics_frames(10)
	assert_true(race.spinning(me), "wheelspin")
	var p := _smoke(s, me)
	assert_true(p != null and p.emitting, "smoking on the spot")
	s.queue_free()

func test_dusty_maps_kick_up_their_own_colour() -> void:
	var r: Array = _race("desert")
	var s: MatchSession = r[0]
	var me: int = r[2]
	await _go(s)
	await CombatHarness.frames(self, s, me, InputFrame.make(1.0), 40)
	await CombatHarness.frames(self, s, me, InputFrame.make(1.0, 1.0, true), 25)
	var p := _smoke(s, me)
	assert_true(p != null and p.emitting, "drifting in the desert")
	assert_eq(p.color, s.arena.theme.kick_color, "the cloud is sand-coloured")
	s.queue_free()
