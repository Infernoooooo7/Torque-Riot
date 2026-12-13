extends TestCase
## M3-17: the weapon-fired / proj_add events carry seed, origin, direction and tick, and a peer that
## only sees those events reproduces the host's projectile path within 0.5 m.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_event_data_reproduces_host_path() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-25, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	var log: Array = []
	s.event_applied.connect(func(k: String, args: Array) -> void: log.append([k, args.duplicate()]))
	var host_path: Array = []
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	for i in 60:
		for p: Projectile in s.combat.projectiles.values():
			host_path.append([s.tick, p.pos_at(float(s.tick))])
		await physics_frames(1)
	var fired: Array = log.filter(func(e: Array) -> bool: return e[0] == "fired")
	assert_eq(fired.size(), 1)
	if fired.size() == 1:
		var f: Array = fired[0][1]
		assert_eq(f.size(), 5, "fired = [kart, weapon, rear, seed, tick]")
	var adds: Array = log.filter(func(e: Array) -> bool: return e[0] == "proj_add")
	assert_eq(adds.size(), 1)
	if adds.is_empty():
		return
	# A "client": rebuild the projectile from the event alone.
	var args: Array = adds[0][1]
	var client := Projectile.new()
	client.kind = int(args[1])
	client.origin = args[3]
	client.velocity = args[4]
	client.target = args[5]
	client.flight = float(args[6])
	client.start_tick = int(args[9])
	var worst := 0.0
	for row: Array in host_path:
		worst = maxf(worst, client.pos_at(float(row[0])).distance_to(row[1]))
	assert_gt(float(host_path.size()), 5.0, "rocket flew")
	assert_lt(worst, 0.5, "client path within %.3f m of host" % worst)
	var ends: Array = log.filter(func(e: Array) -> bool: return e[0] == "proj_end")
	assert_eq(ends.size(), 1, "host reported where it ended")
	if ends.size() == 1:
		var e: Array = ends[0][1]
		assert_lt(client.pos_at(float(e[3])).distance_to(e[1]), 0.8, "end point matches (within one tick of travel)")
