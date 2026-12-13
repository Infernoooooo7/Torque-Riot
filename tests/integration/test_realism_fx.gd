extends TestCase
## Owner: "make the game mechanics more realistic". Tyres leave skid marks when a car drifts or
## slides, and a car that has lost armour smokes from the engine until it is repaired by a respawn.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_drifting_leaves_skid_marks() -> void:
	var s := CombatHarness.session(self)
	var me := s.host_add_kart(1, "Me", Vector3(20, 0, LANE_Z), FACE_WEST)
	s.create_presentation(true)
	CombatHarness.script_local_input(s)
	await physics_frames(3)
	var juice := s.find_child("Juice", true, false) as Juice
	assert_true(juice != null, "presentation has Juice")
	var go := InputFrame.new()
	go.throttle = 1.0
	await CombatHarness.frames(self, s, me, go, 60)
	assert_eq(juice.skid_count, 0, "straight-line driving leaves no marks")
	var drift := InputFrame.new()
	drift.throttle = 1.0
	drift.steer = 1.0
	drift.drift = true
	await CombatHarness.frames(self, s, me, drift, 50)
	assert_gt(float(juice.skid_count), 6.0, "a drift lays tyre marks (%d)" % juice.skid_count)
	var marks := s.find_child("SkidMarks", true, false) as MultiMeshInstance3D
	assert_true(marks != null and marks.multimesh.visible_instance_count > 0, "drawn in one MultiMesh")
	s.queue_free()

func test_damaged_car_smokes_until_respawn() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(0, 0, LANE_Z), FACE_WEST, "B")
	s.create_presentation(false)
	await physics_frames(3)
	await get_tree().process_frame
	var smoke := s.karts[b].find_child("DamageSmoke", true, false) as CPUParticles3D
	assert_true(smoke == null or not smoke.emitting, "healthy: no smoke")
	s.combat.try_hit(b, a, s.karts[a].get_kart_position())
	await get_tree().process_frame
	smoke = s.karts[b].find_child("DamageSmoke", true, false) as CPUParticles3D
	assert_true(smoke != null and smoke.emitting, "one plate gone: engine smoke")
	s.queue_free()
