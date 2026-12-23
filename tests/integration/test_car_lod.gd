extends TestCase
## 1.0.27 (owner: "optimize the game more"): a rival car far from the camera draws as ONE merged mesh
## (every surface but the paint in one shared material, plus the paint: 2 draws instead of ~25) and its
## roof turret as one more. The switch is the renderer's own visibility range, no script per frame:
## the near parts hang off the far mesh (HLOD visibility parent), so near and far never both show.
## The distance is per graphics preset; your own car and the Garage turntable never switch.

const FAR_DRAWS := 3  ## far body (trim + paint) + far turret
const AABB_TOLERANCE := 0.02  ## m
const SPACING := 6.0  ## m between test cars
const EDGE := 1.5  ## m either side of the switch distance

var _world: Node3D
var _old_preset: String

func _init() -> void:
	timeout_s = 300.0

func before_each() -> void:
	_old_preset = GraphicsSettings.preset_name
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()
	_world = DriveHarness.flat_world(self)

func after_each() -> void:
	_world.queue_free()
	GraphicsSettings.preset_name = _old_preset
	GraphicsSettings.apply()

func _car(look: Dictionary, slot: int) -> KartVisual:
	var kart := DriveHarness.spawn(_world, Vector3(slot * SPACING - 20.0, 0.5, 0.0))
	kart.visual.apply_look(look, slot)
	return kart.visual

func _distance() -> float:
	return GraphicsSettings.current.car_lod_distance

## A camera `r` metres from the far body's centre.
func _cam(v: KartVisual, r: float) -> Vector3:
	var far := v.far_body()
	return (far.global_transform * far.get_aabb()).get_center() + Vector3(0.0, 0.0, r)

func _geometry(v: KartVisual) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for n in v.find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).is_visible_in_tree():
			out.append(n as GeometryInstance3D)
	return out

func test_every_car_gets_one_shared_far_mesh() -> void:
	var cars := Prefs.GARAGE.CARS
	var first: Array[KartVisual] = []
	for car in cars.built_for_riot():
		var v := _car({"car": car, "paint": 1}, car)
		var far := v.far_body()
		assert_true(far != null, "%s has a far mesh" % cars.ids[car])
		if far == null:
			continue
		assert_lt(float(far.mesh.get_surface_count()), 2.5, "%s: at most 2 draws for the far body" % cars.ids[car])
		assert_true(far.mesh == CarLod.body_mesh(car), "%s: built once per model and cached" % cars.ids[car])
		first.append(v)
	var twin := _car({"car": 3, "paint": 6}, 9)
	assert_true(twin.far_body().mesh == first[3].far_body().mesh, "two cars of the same model share one mesh")
	await get_tree().process_frame

func test_far_mesh_has_the_body_shape() -> void:
	var cars := Prefs.GARAGE.CARS
	for car in cars.built_for_riot():
		var v := _car({"car": car, "paint": 1}, car)
		var body := v.get_node("Body") as Node3D
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if mi == v.far_body() or v.turret.is_ancestor_of(mi):
				continue
			var bb := (body.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
		var far_box := v.far_body().transform * v.far_body().get_aabb()
		assert_lt(far_box.position.distance_to(box.position), AABB_TOLERANCE, "%s: far mesh starts where the body does (%s vs %s)" % [cars.ids[car], far_box, box])
		assert_lt(far_box.end.distance_to(box.end), AABB_TOLERANCE, "%s: and ends where it does" % cars.ids[car])
		var paint_tris := 0
		var model: Node = (load(cars.models[car]) as PackedScene).instantiate()
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				if KartVisual.surface_kind(mi.mesh.surface_get_name(s)) == "paint":
					paint_tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		model.free()
		var far_paint: PackedInt32Array = v.far_body().mesh.surface_get_arrays(CarLod.PAINT_SURFACE)[Mesh.ARRAY_INDEX]
		assert_eq(far_paint.size() / 3, paint_tris, "%s: the far paint surface is the whole painted body" % cars.ids[car])

func test_near_and_far_never_overlap() -> void:
	for car in [0, 2, 5]:
		var v := _car({"car": car, "paint": 2, "decal": 1}, car)
		var far := v.far_body()
		var d := _distance()
		assert_near(far.visibility_range_begin, d, 0.001, "switches at the preset's distance")
		assert_eq(far.visibility_range_fade_mode, GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED, "a clean switch, no fade")
		var turret_far := v.turret.far_node()
		assert_true(turret_far != null, "the turret has a far mesh too")
		for r in [0.5, d * 0.5, d - EDGE, d + EDGE, d * 2.0, d * 5.0]:
			var cam := _cam(v, r)
			var is_far: bool = r >= d
			assert_eq(RenderBudget.drawn_from(far, cam), is_far, "car %d at %.1f m: far body" % [car, r])
			assert_eq(RenderBudget.drawn_from(turret_far, cam), is_far, "car %d at %.1f m: far turret" % [car, r])
			for g in _geometry(v):
				if g == far or g == turret_far:
					continue
				assert_eq(RenderBudget.drawn_from(g, cam), not is_far, "car %d at %.1f m: %s" % [car, r, v.get_path_to(g)])

func test_a_far_car_costs_three_draws() -> void:
	var cars := Prefs.GARAGE.CARS
	for car in cars.built_for_riot():
		var look := {"car": car, "paint": 3, "decal": 2, "rim": 4, "caliper": 2}
		var v := _car(look, car)
		var pv := KartVisual.new()
		add_child(pv)
		pv.setup_preview()
		pv.apply_look(look, car)
		await get_tree().process_frame
		var before: Dictionary = RenderBudget.estimate(pv)
		var near: Dictionary = RenderBudget.estimate(v, _cam(v, _distance() * 0.5))
		var far: Dictionary = RenderBudget.estimate(v, _cam(v, _distance() * 2.0))
		assert_eq(near["draws"], before["draws"], "%s: the near view is exactly as before" % cars.ids[car])
		assert_lt(float(far["draws"]), FAR_DRAWS + 0.5, "%s far away: %d draws (near: %d)" % [cars.ids[car], far["draws"], near["draws"]])
		pv.queue_free()
	var v := _car({"car": 4, "paint": 1}, 9)
	v.turret.set_gun(&"gun_rocket")  # the launcher is five built parts up close
	await get_tree().process_frame
	var far_rocket: Dictionary = RenderBudget.estimate(v, _cam(v, _distance() * 2.0))
	assert_lt(float(far_rocket["draws"]), FAR_DRAWS + 0.5, "any gun: still %d draws" % far_rocket["draws"])

func test_turret_far_mesh_follows_the_gun() -> void:
	var v := _car({"car": 1, "paint": 1}, 0)
	var tf := v.turret.far_node()
	assert_eq(tf.mesh.get_surface_count(), 1, "one draw for the far turret")
	assert_true(tf.get_parent() == v.turret.yaw_node(), "it still turns toward its target")
	var pistol := tf.mesh
	v.turret.set_gun(&"gun_rocket")
	tf = v.turret.far_node()
	assert_true(tf.mesh != pistol, "the launcher shows far away too")
	assert_true(tf.get_parent() == v.turret.yaw_node())
	await get_tree().process_frame
	var d := _distance()
	for g in _geometry(v):
		if v.turret.is_ancestor_of(g) and g != tf and g.visible and g.name != "Flash":
			assert_false(RenderBudget.drawn_from(g, _cam(v, d * 2.0)), "%s hides far away" % v.turret.get_path_to(g))
	var other := _car({"car": 6, "paint": 4}, 1)
	other.turret.set_gun(&"gun_rocket")
	assert_true(other.turret.far_node().mesh == tf.mesh, "one far mesh per gun, shared")

func test_paint_rims_plates_and_lamps_carry_over() -> void:
	var g := Prefs.GARAGE
	var v := _car({"car": 2, "paint": 5, "finish": 1, "rim": 4, "caliper": 3}, 0)
	var far := v.far_body()
	assert_true(far.get_surface_override_material(CarLod.PAINT_SURFACE) == v._body_mat, "far paint IS the car's paint (colour, finish, flake)")
	assert_eq(v.body_color(), g.paint(5))
	assert_eq(far.get_instance_shader_parameter(&"paint"), g.paint(5), "hull plates in the trim take the paint too")
	var rim: Color = far.get_instance_shader_parameter(&"rim")
	assert_true(rim.a > 0.5 and rim.is_equal_approx(Color(g.rim_colors[4], 1.0)), "gold rims far away (%s)" % rim)
	var cal: Color = far.get_instance_shader_parameter(&"caliper")
	assert_true(cal.a > 0.5 and cal.is_equal_approx(Color(g.caliper_colors[3], 1.0)), "calipers too")
	v.apply_look({"car": 2, "paint": 7, "finish": 0, "rim": 0, "caliper": 0}, 0)
	assert_eq(far.get_instance_shader_parameter(&"paint"), g.paint(7), "repaint carries over")
	assert_lt((far.get_instance_shader_parameter(&"rim") as Color).a, 0.5, "stock rims: the model's own")
	v.set_braking(true)
	assert_near(float(far.get_instance_shader_parameter(&"tail_glow")), KartVisual.brake_material().emission_energy_multiplier, 0.001, "brake lights glow far away")
	v.set_braking(false)
	assert_near(float(far.get_instance_shader_parameter(&"tail_glow")), KartVisual.taillight_material().emission_energy_multiplier, 0.001)
	assert_eq(int(far.get_instance_shader_parameter(&"plates")), 3, "both plates on")
	v.set_plates(1, 2)
	assert_eq(int(far.get_instance_shader_parameter(&"plates")), 1, "a plate came off: gone far away too")
	v.set_plates(0, 2)
	assert_eq(int(far.get_instance_shader_parameter(&"plates")), 0)
	v.set_plates(1, 1)
	assert_eq(int(far.get_instance_shader_parameter(&"plates")), 3, "Glass Hull shows both while alive")
	v.set_ghost_look(true)
	assert_gt(far.transparency, 0.1, "Wreck Echo ghost far away too")
	assert_gt(v.turret.far_node().transparency, 0.1)
	v.set_ghost_look(false)
	assert_near(far.transparency, 0.0, 0.001)

func test_far_mesh_marks_both_plates() -> void:
	for car in [0, 3]:
		var m := CarLod.body_mesh(car)
		var flags: PackedVector2Array = m.surface_get_arrays(CarLod.TRIM_SURFACE)[Mesh.ARRAY_TEX_UV2]
		var seen := {}
		for f in flags:
			var bits := int(f.x + 0.5) & CarLod.PLATE_BITS
			if bits != 0:
				seen[bits] = true
		assert_eq(seen.size(), 2, "car %d: each hull plate can hide on its own far away" % car)

func test_own_car_and_garage_never_switch() -> void:
	var v := _car({"car": 5, "paint": 1}, 0)
	v.is_local = true
	var d := _distance()
	for r in [d * 0.5, d * 3.0]:
		var cam := _cam(v, r)
		assert_false(RenderBudget.drawn_from(v.far_body(), cam), "own car: never the far mesh (%.0f m)" % r)
		for g in _geometry(v):
			assert_true(RenderBudget.drawn_from(g, cam), "own car: %s always drawn (%.0f m)" % [v.get_path_to(g), r])
	v.is_local = false
	assert_true(RenderBudget.drawn_from(v.far_body(), _cam(v, d * 3.0)), "a rival again: far mesh")
	var pv := KartVisual.new()
	add_child(pv)
	pv.setup_preview()
	pv.apply_look({"car": 5, "paint": 1}, 0)
	assert_true(pv.far_body() == null, "garage turntable: no far mesh")
	assert_true(pv.turret.far_node() == null, "nor a far turret")
	for n in pv.find_children("*", "Node3D", true, false):
		assert_true((n as Node3D).visibility_parent.is_empty(), "garage turntable: nothing hangs off a far mesh")
	pv.queue_free()

func test_switch_distance_per_preset() -> void:
	var p := GraphicsSettings.PRESETS
	var order := ["LOW", "MEDIUM", "HIGH", "ULTRA", "RTX UNLOCKED"]
	for i in range(1, order.size()):
		assert_gt(p.find(order[i]).car_lod_distance, p.find(order[i - 1]).car_lod_distance, "%s keeps detail further than %s" % [order[i], order[i - 1]])
	assert_gt(p.find("LOW").car_lod_distance, 10.0, "LOW still shows nearby cars in full")
	var v := _car({"car": 1, "paint": 1}, 0)
	GraphicsSettings.preset_name = "ULTRA"
	GraphicsSettings.apply()
	assert_near(v.far_body().visibility_range_begin, p.find("ULTRA").car_lod_distance, 0.001, "follows a preset change")
	assert_near(v.turret.far_node().visibility_range_begin, p.find("ULTRA").car_lod_distance, 0.001)
