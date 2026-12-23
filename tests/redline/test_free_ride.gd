extends TestCase
## REDLINE-FREE-RIDE (2.2): no countdown, no finish; skills chain up and bank for credits, speed traps, and
## portals from one world into the next with everything you earned.

const LOOK := {"car": "falcata_v10", "paint": "aa2211", "levels": {}}
const ID := "free_ride"

func _init() -> void:
	timeout_s = 110.0

func before_each() -> void:
	RedlineCareerHarness.fresh()

func after_each() -> void:
	RedlineWorldAhead.drop()
	Redline.pending = {}
	RedlineCareerHarness.restore()

func _start(track: String = "neon_bay", rivals: int = 0, extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := RedlineArcade.race(ID, track, rivals, "normal", "clear", LOOK, 5)
	settings["mode"] = Redline.MODE
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Me", "look": {RedlineCars.LOOK_KEY: LOOK}}})
	CombatHarness.script_local_input(s)
	return s

func _mode(s: MatchSession) -> RedlineFreeRide:
	return s.mode as RedlineFreeRide

func _me(s: MatchSession) -> RedlineCar:
	return s.karts[s.local_kart_id] as RedlineCar

func test_you_are_already_rolling() -> void:
	var s := _start("neon_bay", 3)
	await physics_frames(12)
	assert_true(_mode(s).go, "no lights, no countdown")
	assert_gt(_me(s).get_speed(), 25.0, "m/s")
	assert_true(_mode(s).solo(), "your points, not a place")
	assert_gt(_mode(s).time_left, 86400.0, "nobody calls time")
	var path := (s.arena as RedlineTrack).path
	var at: Array[float] = []
	for k: Kart in s.karts.values():
		at.append(path.dist_of(path.closest(k.get_kart_position())))
	for a in at.size():
		for b in a:
			assert_gt(absf(angle_difference(at[a] / path.length * TAU, at[b] / path.length * TAU)) / TAU * path.length, 200.0, "the others are out on the road")

func test_portals_and_traps_stand_clear() -> void:
	for t in RedlineCareer.playable_tracks():
		var s := _start(str(t.id))
		var m := _mode(s)
		var road := s.arena as RedlineTrack
		assert_eq(m.portals.spots.size(), 2, "%s: two ways out" % t.id)
		assert_eq(m.gates.size(), m.rules.gates_per_lap, "%s: traps" % t.id)
		for p: Dictionary in m.portals.spots:
			var at := float(p["s"])
			for g in m.gates:
				assert_gt(absf(m._along(at, g)), 60.0, "%s: portal at %.0f, trap at %.0f" % [t.id, at, g])
			for r in RedlineRamps.spots(road, true):
				var to_ramp := m._along(float(r["from"]), at)
				assert_false(to_ramp > -40.0 and to_ramp < 130.0, "%s: portal at %.0f, ramp at %.0f" % [t.id, at, r["from"]])
			assert_false(road.covered_at(road.path.index_at(at)), "%s: in the open" % t.id)
			var half := road.path.width_at(road.path.index_at(at)) * 0.5
			assert_lt(absf(float(p["lane"])) + RedlinePortals.RADIUS, half + 0.9, "%s: on the road" % t.id)
			assert_gt(half + absf(float(p["lane"])) - RedlinePortals.RADIUS, 7.0, "%s: room to drive past" % t.id)
		s.queue_free()
		await get_tree().process_frame

func test_skills_chain_and_bank() -> void:
	var s := _start()
	var m := _mode(s)
	await physics_frames(5)
	var before := RedlineProfile.credits
	var id := s.local_kart_id
	m.host_skill(id, 100.0)
	assert_eq(m.chain_of(id), [100.0, 1])
	m.host_skill(id, 100.0)
	m.host_skill(id, 100.0)
	assert_eq(m.chain_of(id), [300.0, 3], "every skill in a row is worth one more")
	assert_eq(m.points_of(id), 0.0, "nothing is yours yet")
	assert_true(m.clock_text(id).contains("x3"), m.clock_text(id))
	assert_false(m.races(), "no order, no lights")
	await physics_frames(int(m.rules.chain_s * 60.0) + 10)
	assert_eq(m.points_of(id), 900.0, "a pause banks it")
	assert_eq(m.chain_of(id), [0.0, 1])
	assert_eq(RedlineProfile.credits - before, roundi(900.0 * m.rules.credits_per_point), "and pays")
	m.host_skill(id, 100.0)
	_me(s).wall_hit.emit(m.rules.loses_at + 1.0)
	assert_eq(m.chain_of(id), [0.0, 1], "a crash loses it")
	await physics_frames(int(m.rules.chain_s * 60.0) + 10)
	assert_eq(m.points_of(id), 900.0)

func test_driving_well_scores() -> void:
	var s := _start("costa_alta", 4)
	var m := _mode(s)
	var brain := RedlineDriver.new(s.arena.get_waypoints())
	brain.setup_race(s, s.local_kart_id, 11)
	brain.apply_difficulty(BotDifficulty.get_def("hard"))
	s.input_source = func(tick: int) -> InputFrame: return brain.think(_me(s), tick)
	var traps := CombatHarness.count_events(s, "free_trap")
	var before := RedlineProfile.credits
	await physics_frames(60 * 60)
	print("  a minute by a rival's driver: %d points, %d credits, %d traps, best chain %d" % [m.points_of(s.local_kart_id), RedlineProfile.credits - before, traps.size(), m.best_chain])
	assert_gt(m.points_of(s.local_kart_id), 300.0)
	assert_gt(traps.size(), 1, "speed traps count")

## Steer for the portal's side of the road, by InputFrames.
func _toward(s: MatchSession, lane: float) -> InputFrame:
	var c := _me(s)
	var road := s.arena as RedlineTrack
	var i := road.path.closest(c.get_kart_position())
	var ahead := road.path.surface_point(road.path.dist_of(i) + maxf(25.0, c.get_speed() * 0.7), lane)
	var to := ahead - c.get_kart_position()
	return InputFrame.make(1.0 if c.get_speed() < 45.0 else 0.0, clampf(c.forward_dir().signed_angle_to(to.normalized(), Vector3.UP) * -3.0, -1.0, 1.0))

func test_a_portal_takes_you_on() -> void:
	var probe := _start("costa_alta")
	var spot: Dictionary = _mode(probe).portals.spots[0]
	probe.queue_free()
	await get_tree().process_frame
	var s := _start("costa_alta", 0, {"free_from": float(spot["s"]) - 260.0, "free_points": 1200.0, "free_seen": ["neon_bay", "costa_alta"]})
	var m := _mode(s)
	assert_eq(m.points_of(s.local_kart_id), 1200.0, "what you had comes with you")
	assert_false(["neon_bay", "costa_alta"].has(m.next_world), "somewhere new first: %s" % m.next_world)
	var gone: Array[Dictionary] = []
	m.travel.connect(func(to: Dictionary) -> void: gone.append(to))
	s.input_source = func(_tick: int) -> InputFrame: return _toward(s, float(spot["lane"]))
	for i in 60 * 12:
		await physics_frames(1)
		if not gone.is_empty():
			break
	assert_eq(gone.size(), 1, "through the ring")
	if gone.is_empty():
		return
	assert_eq(gone[0]["track"], m.next_world)
	assert_true((gone[0]["free_seen"] as Array).has(m.next_world))
	assert_gt(float(gone[0]["free_points"]), 1200.0, "a new world is a skill itself")
	assert_gt(float(gone[0]["free_speed"]), 25.0)
	assert_eq(gone[0][RedlineArcade.KEY], ID)
	if gone.size() > 0:
		assert_eq(gone[0]["player_look"], LOOK, "the same car, paint and upgrades")

func test_driving_past_a_portal_changes_where_it_leads() -> void:
	var probe := _start("costa_alta")
	var spot: Dictionary = _mode(probe).portals.spots[0]
	probe.queue_free()
	await get_tree().process_frame
	var s := _start("costa_alta", 0, {"free_from": float(spot["s"]) - 200.0})
	var m := _mode(s)
	var first := m.next_world
	var gone: Array[Dictionary] = []
	m.travel.connect(func(to: Dictionary) -> void: gone.append(to))
	s.input_source = func(_tick: int) -> InputFrame: return _toward(s, -float(spot["lane"]))
	await physics_frames(60 * 9)
	assert_eq(gone.size(), 0, "nobody is pulled in")
	assert_ne(m.next_world, first, "the next one leads somewhere else")

func test_the_next_world_is_built_meanwhile() -> void:
	RedlineWorldAhead.build("red_mesa")
	var t := RedlineWorldAhead.take("red_mesa")
	assert_true(t != null, "built")
	assert_true(t.assembled)
	t.free()
	RedlineWorldAhead.build("red_mesa")
	assert_true(RedlineWorldAhead.take("neon_bay") == null, "not that one")
	RedlineWorldAhead.build("red_mesa")
	var a := Redline.make_arena({"track": "red_mesa"}) as RedlineTrack
	assert_true(a.assembled, "a match walks straight in")
	a.free()

func test_it_is_yours_alone() -> void:
	var d := RedlineArcade.by_id(ID)
	assert_true(d.offline, "no Wi-Fi: everybody would need the same portal")
	assert_eq(d.rivals_min, 0, "an empty road is allowed")
	for other in RedlineArcade.all():
		assert_eq(other.offline, other.id == ID, other.id)
