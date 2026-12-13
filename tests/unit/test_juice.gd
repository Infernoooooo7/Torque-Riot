extends TestCase
## M3-13: juice values and scoping — local only, attacker/victim only, pooled particles.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_juice_parameters_in_spec() -> void:
	var d: ModeDef = load("res://data/modes/scrap_brawl.tres")
	assert_near(d.hitstop_ms, 50.0, 10.0)
	assert_true(d.shake_ms <= 120.0, "shake <= 120 ms")
	assert_near(d.duck_db, -6.0, 0.5)
	assert_near(d.duck_ms, 500.0, 50.0)

func test_shake_only_for_attacker_or_victim_and_duck_on_smash() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	var c := CombatHarness.kart(s, Vector3(-20, 0, LANE_Z), FACE_WEST, "C")
	s.create_presentation(false)
	var juice := s.juice
	juice.camera = KartCamera.new()
	add_child(juice.camera)
	await physics_frames(5)
	s.combat.try_hit(c, b, Vector3(-8, 0, LANE_Z))  # bystander smash: not me
	await physics_frames(1)
	assert_eq(juice.haptic_calls.size(), 0, "no haptics for others' fights")
	assert_eq(juice.shake_left_ms, 0.0, "no shake for others' fights")
	assert_lt(Audio.duck_db, -1.0, "smash ducks the mix")
	s.combat.try_hit(b, me, Vector3(10, 0, LANE_Z))  # I smash B
	await physics_frames(1)
	assert_eq(juice.haptic_calls.size(), 1, "haptic kick for my smash")
	assert_gt(juice.shake_left_ms, 0.0, "shake for my smash")
	assert_true(juice.shake_left_ms <= 120.0)
	assert_gt(juice.hitstop_left_ms, 0.0, "hitstop")
	await physics_frames(12)
	assert_eq(juice.hitstop_left_ms, 0.0, "hitstop over after ~50 ms")

func test_particle_pool_never_grows() -> void:
	var pool := ParticlePool.new(8)
	add_child(pool)
	for i in 100:
		pool.burst(Vector3(i, 0, 0), Color.WHITE)
	assert_eq(pool.count(), 8)
	assert_eq(pool.get_child_count(), 8)
