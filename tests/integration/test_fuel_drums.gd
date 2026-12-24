extends TestCase
## 2.8: fuel drums. Shot, caught in a blast or rammed at speed they go off, take a plate from everyone
## near who has a clear line to them (the shooter gets the credit), set each other off and come back.

const FACE_WEST := PI * 0.5
const LANE_Z := 34.0

var s: MatchSession

func before_each() -> void:
	s = CombatHarness.session(self, {"drums": true, "sidearm": true})
	await physics_frames(4)

func _drums() -> FuelDrums:
	return s.combat.drums

## A lane of our own: the first two groups moved to where the test needs them, the rest away.
func _lane(first: Vector3, second: Vector3 = Vector3(-60, 0, -60)) -> void:
	_drums().setup(s.combat, PackedVector3Array([first, second]))
	await physics_frames(2)

func test_they_stand_in_the_yard_out_of_the_way() -> void:
	var r: DrumRules = FuelDrums.RULES
	var at := s.arena.get_drum_points(r)
	assert_gt(float(at.size()), r.count - 0.5, "all groups found a place")
	for p in at:
		for q: Vector3 in s.arena.get_crate_points() + s.arena.get_spawn_points():
			assert_gt(p.distance_to(q), r.clear_of - 0.01, "drums at %s near %s" % [p, q])
		var way := s.arena.get_waypoints()
		for i in way.size():
			var on := Geometry3D.get_closest_point_to_segment(p, way[i], way[(i + 1) % way.size()])
			assert_gt(p.distance_to(on), r.clear_of - 0.01, "drums at %s on the bots' way" % p)

func test_a_shot_sets_them_off_and_the_shooter_gets_the_credit() -> void:
	await _lane(Vector3(-4, 0, LANE_Z))
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var t := CombatHarness.kart(s, Vector3(-4, 0, LANE_Z - 3.5), FACE_WEST, "T")
	await physics_frames(10)
	var hits := CombatHarness.count_events(s, "hit")
	await CombatHarness.fire(self, s, a)
	await physics_frames(3)
	assert_false(_drums().is_live(0), "gone")
	assert_eq(s.combat.hull(t).plates, 1, "the car beside them lost a plate")
	assert_eq(s.combat.hull(a).plates, 2, "the shooter 14 m away did not")
	assert_true(hits.size() == 1 and int(hits[0][1]) == a, "credited to the shooter")

func test_cover_shields_from_the_blast() -> void:
	var spec: Array = s.arena.container_specs[0]
	var box := s.arena._s(spec[0])
	await _lane(Vector3(box.x, 0, box.z + 2.4))
	var t := CombatHarness.kart(s, Vector3(box.x, 0, box.z - 2.4), FACE_WEST, "T")
	await physics_frames(10)
	_drums().host_blast(_drums().drums[0].pos, 1.0, -1, s.tick)
	await physics_frames(20)
	assert_false(_drums().is_live(0), "gone")
	assert_eq(s.combat.hull(t).plates, 2, "safe behind the container")

func test_one_group_sets_off_the_next() -> void:
	await _lane(Vector3(-4, 0, LANE_Z), Vector3(-8, 0, LANE_Z))
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(10)
	await CombatHarness.fire(self, s, a)
	assert_true(_drums().is_live(1), "not at once")
	await physics_frames(int(FuelDrums.RULES.chain_delay * 60.0) + 3)
	assert_false(_drums().is_live(1), "a moment later")

func test_ramming_costs_a_plate_and_creeping_does_not() -> void:
	await _lane(Vector3(-4, 0, LANE_Z))
	var a := CombatHarness.kart(s, Vector3(2, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(10)
	var f := InputFrame.new()
	f.throttle = 0.25
	await CombatHarness.frames(self, s, a, f, 25)
	assert_true(_drums().is_live(0), "touched slowly they stay")
	s._remove_kart(a)
	await _lane(Vector3(-12, 0, LANE_Z))
	var b := CombatHarness.kart(s, Vector3(16, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	f.throttle = 1.0
	await CombatHarness.frames(self, s, b, f, 150)
	assert_false(_drums().is_live(0), "rammed at speed they go off")
	assert_eq(s.combat.hull(b).plates, 1, "and it costs a plate")

func test_passing_close_beside_them_is_safe() -> void:
	await _lane(Vector3(0, 0, LANE_Z))
	var a := CombatHarness.kart(s, Vector3(18, 0, LANE_Z + 2.0), FACE_WEST, "A")
	await physics_frames(10)
	var f := InputFrame.new()
	f.throttle = 1.0
	await CombatHarness.frames(self, s, a, f, 120)
	assert_lt(s.karts[a].get_kart_position().x, -4.0, "drove past")
	assert_true(_drums().is_live(0), "2 m beside their middle is not a ram")

func test_they_come_back_but_not_under_a_car() -> void:
	await _lane(Vector3(-4, 0, LANE_Z))
	_drums().host_blast(_drums().drums[0].pos, 1.0, -1, s.tick)
	await physics_frames(20)
	assert_false(_drums().is_live(0), "gone")
	assert_eq((_drums().drums[0].body as StaticBody3D).collision_layer, 0, "nothing left to drive into")
	var t := CombatHarness.kart(s, Vector3(-4, 0, LANE_Z), FACE_WEST, "T")
	await physics_frames(int(FuelDrums.RULES.back_after * 60.0) + 10)
	assert_false(_drums().is_live(0), "not under a car")
	var f := InputFrame.new()
	f.throttle = 1.0
	await CombatHarness.frames(self, s, t, f, 90)
	assert_true(_drums().is_live(0), "back once it left")

func test_off_when_the_lobby_or_the_mode_says_so() -> void:
	for extra: Dictionary in [{"drums": false}, {"drums": true, "mode": "tick_tock"}, {"drums": true, "mode": "race", "track": "riot_ring"}]:
		var o := CombatHarness.session(self, extra)
		await physics_frames(2)
		assert_eq(o.combat.drums.drums.size(), 0, "none with %s" % extra)
		o.queue_free()
		await physics_frames(2)

func _bot(at: Vector3, heading: float, goal: Vector3) -> Array:
	for cid: int in s.combat.crates:
		s.combat.crates[cid]["active"] = false  # nothing else to go for
	s.combat.shield_pickups.clear()
	var id := CombatHarness.kart(s, at, heading, "Bot")
	var b := BotDriver.new(PackedVector3Array([goal]))
	b.combat = s.combat
	b.kart_id = id
	return [id, b]

func test_bots_drive_round_them() -> void:
	for off: float in [0.0, 0.6, -0.6]:
		await _lane(Vector3(0, 0, LANE_Z))
		var goal := Vector3(-18, 0, LANE_Z)
		var made := _bot(Vector3(18, 0, LANE_Z + off), FACE_WEST, goal)
		var past := false
		for i in 420:
			await CombatHarness.frames(self, s, made[0], (made[1] as BotDriver).think(s.karts[made[0]], s.tick), 1)
			past = past or s.karts[made[0]].get_kart_position().x < goal.x * 0.5
		assert_true(_drums().is_live(0), "not rammed (%.1f m beside their middle)" % off)
		assert_true(past, "and it got past")
		s._remove_kart(made[0])

func test_bots_shoot_them_when_a_rival_is_near() -> void:
	await _lane(Vector3(0, 0, LANE_Z))
	var made := _bot(Vector3(14, 0, LANE_Z), FACE_WEST, Vector3(-30, 0, LANE_Z))
	var b: BotDriver = made[1]
	await physics_frames(10)
	assert_false(b.think(s.karts[made[0]], s.tick).fire, "nobody there: not worth it")
	CombatHarness.kart(s, Vector3(-1, 0, LANE_Z - 4.0), FACE_WEST, "T")
	await physics_frames(10)
	assert_true(b.think(s.karts[made[0]], s.tick).fire, "a rival beside them")
