extends TestCase
## Regression tests for the M4 review findings (friendly fire, lives winner, beacon sync, score
## limits per mode, weapon toggles, strip arming, Tick Charge reuse, shift cadence, steals at 0).

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_crew_tick_charge_and_rams_never_hit_crewmates() -> void:
	var s := CombatHarness.session(self, {"mode": "crew_brawl", "teams": 2})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")     # team 0
	CombatHarness.kart(s, Vector3(40 - 75, 0, -30), 0.0, "Far")                # team 1, out of the way
	var c := CombatHarness.kart(s, Vector3(-4, 0, LANE_Z), FACE_WEST, "C")     # team 0, ahead of A
	await physics_frames(10)
	CombatHarness.give(s, a, &"tick_charge")
	await CombatHarness.fire(self, s, a)
	await physics_frames(60)
	assert_ne(s.combat.tick_holder, c, "doesn't stick to a crewmate")
	# Shielded A rams crewmate C: no smash.
	CombatHarness.give(s, a, &"bulwark_plate")
	await CombatHarness.fire(self, s, a)
	await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 60)
	assert_false(s.combat.hull(c).smashed, "no friendly ram smash")

func test_last_kart_standing_wins_even_with_fewer_points() -> void:
	var s := CombatHarness.session(self, {"lives": 1, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	var c := CombatHarness.kart(s, Vector3(-20, 0, LANE_Z - 10), FACE_WEST, "C")
	await physics_frames(10)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)  # A smashes B: A 1 point, B out
	await physics_frames(40)
	s.combat.smash(a, -1)  # A crushed by the world (Crane Drop): A out
	await physics_frames(int(3.5 * 60))
	assert_true(s.mode.over, "one kart left")
	assert_eq(s.mode.winner_id(), c, "C survived and wins despite 0 points")

func test_beacon_drop_carries_exact_countdown_to_clients() -> void:
	var c := MatchSession.new()
	add_child(c)
	c.setup(false, {"mode": "beacon_hold"}, {})
	c.client_spawn(0, 5, "H", Vector3(30, 0, 0), 0.0)
	c.on_event("beacon", [0, Vector3(30, 0, -8)])
	c.on_event("countdown", [0, 59.2, Vector3(30, 0, -8)])
	c.on_event("beacon", [-1, Vector3(30, 0, -6), 0, 59.017])
	assert_near(float((c.mode as BeaconHold).countdowns[0]), 59.017, 0.0001)

func test_beacon_ignores_score_limit() -> void:
	var s := CombatHarness.session(self, {"mode": "beacon_hold", "score_limit": 1, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(40)
	assert_false(s.mode.over, "a smash never ends Beacon Hold")

func test_per_mode_score_limits() -> void:
	var s := CombatHarness.session(self, {"mode": "crew_brawl", "score_limits": {"scrap_brawl": 3}})
	assert_eq(s.mode.def.score_limit, 25, "Crew Brawl keeps its own default")

func test_all_weapons_off_means_no_crates() -> void:
	var s := CombatHarness.session(self, {"weapons": []})
	assert_eq(s.combat.crates.size(), 0)

func test_own_fresh_strip_does_not_boost_dodger() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(5)
	var boosts: Array[int] = []
	s.karts[a].boost_started.connect(func(t: int) -> void: boosts.append(t))
	CombatHarness.give(s, a, &"overdrive_cell")
	var f := InputFrame.make(0.0, 1.0)
	f.fire = true
	f.rear_modifier = true
	await CombatHarness.frames(self, s, a, f, 1)
	await CombatHarness.frames(self, s, a, InputFrame.new(), 10)
	assert_eq(boosts.size(), 0, "no boost from its own strip")

func test_second_tick_charge_is_kept_while_one_is_live() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-4, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	CombatHarness.give(s, a, &"tick_charge")
	await CombatHarness.fire(self, s, a)
	await physics_frames(40)
	assert_ne(s.combat.tick_holder, -1)
	CombatHarness.give(s, a, &"tick_charge")
	await CombatHarness.fire(self, s, a)
	assert_eq(s.combat.hull(a).weapon, &"tick_charge", "kept for later")

func test_shifts_start_every_interval() -> void:
	var s := CombatHarness.session(self, {"shifts": ["blackout"], "shift_interval": 20.0, "round_time": 120.0})
	var starts: Array[int] = []
	s.event_applied.connect(func(k: String, _a: Array) -> void:
		if k == "shift_start":
			starts.append(s.tick))
	while starts.size() < 2 and s.tick < 60 * 60:
		await physics_frames(30)
	assert_eq(starts.size(), 2)
	if starts.size() == 2:
		assert_near((starts[1] - starts[0]) / 60.0, 20.0, 0.6, "starts are one interval apart")

func test_ghost_steal_needs_a_point_to_steal() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var killer := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "K")
	var v := CombatHarness.kart(s, Vector3(2, 0, LANE_Z), -FACE_WEST, "V")
	await physics_frames(5)
	s.on_event("smash", [v, killer])  # host event: the killer smashed V (scores +1)...
	s.mode.scores[killer] = 0  # ...then lost it before V's ghost reaches them (setup)
	await CombatHarness.frames(self, s, v, InputFrame.make(1.0), 160)
	assert_eq(int(s.mode.scores[v]), 0, "nothing created out of thin air")

func test_eliminated_player_sees_spectating() -> void:
	var s := CombatHarness.session(self, {"lives": 1, "glass_hull": true})
	var me := s.host_add_kart(1, "Me", Vector3(-8, 0, LANE_Z), FACE_WEST)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-20, 0, LANE_Z - 10), FACE_WEST, "C")
	var hud := s.create_presentation(false)
	await physics_frames(10)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(int(3.6 * 60))
	assert_true(s.combat.hull(me).eliminated)
	assert_eq((hud.find_child("Status", true, false) as Label).text, "OUT OF LIVES — SPECTATING")
