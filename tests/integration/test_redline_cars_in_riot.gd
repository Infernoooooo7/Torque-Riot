extends TestCase
## 2.1.0 (owner: "the graphics are so insane in redline, even the car models. Why can't it be the same on
## riot?"): every REDLINE car can be driven in RIOT, with its own model, paint, wheels and engine, a gun on
## the roof and the same kart ball underneath as every other car.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5
const SIZE := Vector3(1.35, 0.9, 3.0)  ## m a car may measure (the ball and the hitbox stay the same for all)

var _old_preset: String

func before_each() -> void:
	_old_preset = GraphicsSettings.preset_name
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func after_each() -> void:
	GraphicsSettings.preset_name = _old_preset
	GraphicsSettings.apply()

func _ours() -> Array[int]:
	var out: Array[int] = []
	for i in Prefs.GARAGE.CARS.count():
		if not Prefs.GARAGE.CARS.spec(i).is_empty():
			out.append(i)
	return out

func _preview(look: Dictionary) -> KartVisual:
	var v := KartVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look(look, 6)
	return v

func test_every_redline_car_is_in_the_roster() -> void:
	var cars := Prefs.GARAGE.CARS
	assert_eq(cars.count(), 9 + RedlineCars.cars().size())
	assert_eq(cars.ids[0], "scrap_kart", "saved choices still mean the same car")
	for spec in RedlineCars.cars():
		var i := cars.index_of(str(spec.id))
		assert_true(i >= 9, "%s is there, after the old ones" % spec.id)
		assert_eq(cars.names[i], spec.display_name)
		assert_eq(cars.engines[i], spec.engine_voice, "%s sounds like itself" % spec.id)
	for list: Array in [cars.names, cars.taglines, cars.models, cars.headlights, cars.hoods, cars.hood_tilts, cars.lets_go, cars.engines, cars.exhausts, cars.exhaust_pairs, cars.specs]:
		assert_eq(list.size(), cars.count(), "one entry per car")

func test_the_body_is_the_redline_model_at_riots_size() -> void:
	for i in _ours():
		var v := _preview({"car": i, "paint": 5})
		var shell := v.shell()
		var id := Prefs.GARAGE.CARS.ids[i]
		assert_true(shell != null and str(shell.spec.id) == id, id)
		var box := shell.body_aabb()
		var size := box.size * shell.scale.x
		assert_true(size.x < SIZE.x and size.y < SIZE.y and size.z < SIZE.z and size.z > 2.2, "%s is %s" % [id, size])
		assert_eq(v.body_color(), Prefs.GARAGE.paint(5), "%s wears the garage paint" % id)
		assert_true(v.turret != null and v.turret.position.y > 0.35 and v.turret.position.y < box.end.y * shell.scale.x + 0.05, "%s: gun on the roof (%.2f)" % [id, v.turret.position.y])
		v.free()

func test_look_choices_reach_the_model() -> void:
	var i := Prefs.GARAGE.CARS.index_of("tyrfing_r")
	var v := _preview({"car": i, "paint": 2, "rim": 4, "caliper": 1, "finish": 0, "decal": 1})
	var shell := v.shell()
	assert_eq(shell.rim_color(), Prefs.GARAGE.rim_colors[4])
	assert_eq(shell.caliper_color(), Prefs.GARAGE.caliper_colors[1])
	var paint := shell.paint_material() as ShaderMaterial
	assert_eq(int(paint.get_shader_parameter(&"livery")), 1, "stripes over the whole car")
	var gloss: float = paint.get_shader_parameter(&"gloss_rough")
	v.apply_look({"car": i, "paint": 2, "finish": 2, "decal": 0}, 6)
	assert_gt(float(paint.get_shader_parameter(&"gloss_rough")), gloss + 0.2, "matte is matte")
	assert_eq(int(paint.get_shader_parameter(&"livery")), 0)
	assert_ne(shell.rim_color(), Prefs.GARAGE.rim_colors[4], "stock rims again")
	v.apply_look({"car": 2, "paint": 1}, 6)
	assert_true(v.shell() == null and v.car_index == 2, "and back to one of the old cars")
	v.free()

func test_drives_like_every_other_car() -> void:
	var finals: Array = []
	for car: int in [0, _ours()[5], _ours()[17]]:
		var s := CombatHarness.session(self)
		var k := CombatHarness.kart(s, Vector3(20, 0, LANE_Z), FACE_WEST, "K")
		var kart: Kart = s.karts[k]
		kart.visual.apply_look({"car": car}, k)
		var f := InputFrame.make(1.0)
		f.steer = 0.4
		await CombatHarness.frames(self, s, k, f, 90)
		finals.append(kart.get_kart_position())
		if car > 0:
			var turn := kart.visual.shell().wheel_turn()
			assert_lt(turn.x, -0.1, "front wheels steer")
			assert_ne(turn.y, 0.0, "and roll")
			f.throttle = -1.0
			await CombatHarness.frames(self, s, k, f, 3)
			assert_true(kart.visual.shell().braking, "brake lights")
		s.queue_free()
		await get_tree().process_frame
	for p: Vector3 in finals:
		assert_lt(p.distance_to(finals[0]), 0.01, "same inputs, same path")

func test_a_rival_gets_cheaper_with_distance() -> void:
	var world := DriveHarness.flat_world(self)
	var d := GraphicsSettings.current.car_lod_distance
	for i in _ours():
		var kart := DriveHarness.spawn(world, Vector3(0, 0.5, 0))
		kart.visual.apply_look({"car": i, "paint": 1}, 1)
		await get_tree().process_frame
		var at := kart.visual.global_position
		var id := Prefs.GARAGE.CARS.ids[i]
		var near: Dictionary = RenderBudget.estimate(kart.visual, at + Vector3(0, 0, 3.0))
		var mid: Dictionary = RenderBudget.estimate(kart.visual, at + Vector3(0, 0, d * 0.5))
		var far: Dictionary = RenderBudget.estimate(kart.visual, at + Vector3(0, 0, d * 1.5))
		assert_gt(float(near["tris"]), float(mid["tris"]) * 1.5, "%s: %d -> %d triangles" % [id, near["tris"], mid["tris"]])
		assert_lt(float(far["tris"]), 7000.0, "%s far away: %d triangles, the gun's 4300 among them" % [id, far["tris"]])
		assert_lt(float(far["draws"]), 5.5, "%s far away: %d draws" % [id, far["draws"]])
		kart.queue_free()
	world.queue_free()

func test_a_wreck_is_one_car_not_all_its_levels_of_detail() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	s.looks[a] = {"car": _ours()[3], "paint": 1}
	s.create_presentation(false)
	(s.karts[a] as Kart).visual.apply_look(s.looks[a], a)
	await physics_frames(3)
	s.combat.try_hit(a, b, Vector3(-8, 0, LANE_Z))
	await physics_frames(1)
	var wreck := s.get_node_or_null("Wreck%d" % a) as Node3D
	assert_true(wreck != null, "it blew up")
	if wreck != null:
		var near: Dictionary = RenderBudget.estimate(wreck, wreck.find_children("*", "MeshInstance3D", true, false)[0].global_position + Vector3(0, 0, 3))
		assert_lt(float(near["tris"]), 60000.0, "%d triangles" % near["tris"])
		for mi: MeshInstance3D in wreck.find_children("*", "MeshInstance3D", true, false):
			assert_false(mi.mesh is PlaneMesh, "no burnt shadow on the road")
	s.queue_free()

func test_bots_mostly_drive_the_new_cars() -> void:
	var ours := _ours()
	var r := RivalRoster.get_roster()
	var n := r.cars.filter(func(id: String) -> bool: return ours.has(Prefs.GARAGE.CARS.index_of(id))).size()
	assert_gt(float(n) / r.count(), 0.6, "%d of %d rivals" % [n, r.count()])

## Changing from a car built for RIOT to one of REDLINE's and back leaves nothing tied to the old body
## (the exhaust smoke outlives it).
func test_swapping_between_both_kinds_of_car() -> void:
	GreyboxArena.force_dressing = true  # smoke is dressing
	var cars := Prefs.GARAGE.CARS
	var s := CombatHarness.session(self)
	var id := CombatHarness.kart(s, Vector3(0, 0.5, 0), 0.0, "Car")
	var v := (s.karts[id] as Kart).visual
	for car: int in [1, cars.count() - 1, 2, cars.count() - 2, 0]:
		v.apply_look({"car": car}, 0)
		await get_tree().process_frame
		var smoke := v.exhaust_smoke()
		assert_eq(smoke.visibility_parent.is_empty(), not cars.spec(car).is_empty(), "%s: smoke tied to a body that is there" % cars.ids[car])
		if not smoke.visibility_parent.is_empty():
			assert_eq(smoke.get_node(smoke.visibility_parent), v.far_body())
	s.queue_free()
	GreyboxArena.force_dressing = false
