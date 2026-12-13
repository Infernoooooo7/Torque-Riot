extends TestCase
## M4-07: oil lowers grip, tar lowers speed, boost strips boost (incl. Overdrive rear strip); zones
## expire at 8 s; host owns lifetime; clients add/remove decals from events.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_zones_expire_at_8s() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(5)
	CombatHarness.give(s, a, &"slick_can")
	await CombatHarness.fire(self, s, a)
	var ends := CombatHarness.count_events(s, "ent_end")
	var t0 := s.tick
	while ends.is_empty() and s.tick - t0 < 700:
		await physics_frames(1)
	assert_near((s.tick - t0) / 60.0, s.mode.def.zone_life, 0.1, "oil gone at ~8 s")

func test_overdrive_rear_strip_boosts_another_kart() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(22, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(5)
	CombatHarness.give(s, a, &"overdrive_cell")
	var f := InputFrame.make(0.0, 1.0)
	f.fire = true
	f.rear_modifier = true
	await CombatHarness.frames(self, s, a, f, 1)
	await CombatHarness.frames(self, s, a, InputFrame.new(), 1)
	var strips := 0
	for e: WorldEntity in s.combat.entities.values():
		if e.kind == WorldEntity.Kind.STRIP:
			strips += 1
	assert_eq(strips, 1, "dodge left a boost strip")
	var boosts: Array[int] = []
	s.karts[b].boost_started.connect(func(t: int) -> void: boosts.append(t))
	await CombatHarness.frames(self, s, b, InputFrame.make(0.7), 90)
	assert_eq(boosts, [s.mode.def.strip_boost_tier] as Array[int], "B boosted once crossing the strip")

func test_client_renders_and_removes_zone_decals() -> void:
	var c := MatchSession.new()
	add_child(c)
	c.setup(false, {"mode": "scrap_brawl"}, {})
	c.on_event("ent_add", [500, WorldEntity.Kind.TAR, 3, Vector3(0, 0, 20), 4.0, 0, 9999])
	var e: WorldEntity = c.combat.entities.get(500)
	assert_true(e != null and e.node != null and is_instance_valid(e.node), "decal drawn on the client")
	c.on_event("ent_end", [500, false])
	await physics_frames(1)
	assert_false(c.combat.entities.has(500), "removed on the host's event")
