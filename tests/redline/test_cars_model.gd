extends TestCase
## The REDLINE car models (tools/blender/) keep the contract in docs/redline/CONTRACT.md, "Car model", and
## RedlineCarVisual shows them: paint, upgrades, wheels at their true size, levels of detail, no kart parts.

const WHEELS: Array[String] = ["FL", "FR", "RL", "RR"]
const MESHES: Array[String] = ["Body", "Body_LOD1", "Body_LOD2", "Wheels", "Wheels_LOD1"]
## Draw calls per car with every upgrade on, contact shadow included: near, LOD1, LOD2.
const DRAWS: Array[int] = [10, 6, 3]
const LOD0_TRIS := 45000
const LOD1_TRIS := 16000
const LOD2_TRIS := 3000
const MAX_BYTES := 2_500_000

func _made() -> Array[RedlineCarSpec]:
	var out: Array[RedlineCarSpec] = []
	for s in RedlineCars.cars():
		if ResourceLoader.exists(s.model):
			out.append(s)
	return out

func _model(s: RedlineCarSpec) -> Node3D:
	var n := (load(s.model) as PackedScene).instantiate() as Node3D
	add_child(n)
	return n

static func _tris(mi: MeshInstance3D) -> int:
	var t := 0
	for i in mi.mesh.get_surface_count():
		t += (mi.mesh as ArrayMesh).surface_get_array_index_len(i) / 3
	return t

func _between(v: float, low: float, high: float, msg: String) -> void:
	assert_true(v >= low and v <= high, "%s: %.3f is within %.2f..%.2f" % [msg, v, low, high])

func _shown(id: String, levels: Dictionary = {}, paint: String = "ff0000") -> RedlineCarVisual:
	var v := RedlineCarVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look({"car": id, "paint": paint, "levels": levels}, 0)
	return v

func test_every_finished_model_has_the_contract_nodes_and_surfaces() -> void:
	assert_eq(_made().size(), RedlineCars.cars().size(), "every car is made")
	for s in _made():
		var m := _model(s)
		for n: String in MESHES + (["Exhaust_0", "Nitro_0", "Headlight_L", "Headlight_R", "Taillight_L", "Taillight_R", "Hood_Cam", "Driver_Cam"] as Array[String]):
			assert_true(m.has_node(n), "%s: node %s" % [s.id, n])
		for w in WHEELS:
			assert_true(m.has_node("Wheel_" + w) and m.has_node("Brake_" + w), "%s: hub markers %s" % [s.id, w])
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var kind: String = mi.mesh.surface_get_name(i)
				assert_true(["paint", "glass", "parts"].has(kind), "%s %s: surface '%s' is in the contract" % [s.id, mi.name, kind])
				if kind == "parts":
					assert_false(RedlineMaterials.kinds_in(mi.mesh, i).has("?"), "%s %s: only known kinds" % [s.id, mi.name])
		var body := _kinds(m.get_node("Body") as MeshInstance3D)
		for k: String in ["trim", "interior", "light_tail", "light_head", "light_drl", "grille"]:
			assert_true(body.has(k), "%s: the body has %s" % [s.id, k])
		var gear := _kinds(m.get_node("Wheels") as MeshInstance3D)
		gear.sort()
		assert_eq(gear, ["caliper", "disc", "rim", "trim", "tyre"] as Array[String], "%s: wheels and brakes" % s.id)
		m.queue_free()

func _kinds(mi: MeshInstance3D) -> Array[String]:
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_name(i) == "parts":
			return RedlineMaterials.kinds_in(mi.mesh, i)
	return []

func test_triangle_and_file_budgets() -> void:
	for s in _made():
		var m := _model(s)
		var tris := {}
		for n in MESHES:
			tris[n] = _tris(m.get_node(n) as MeshInstance3D)
		assert_lt(tris["Body"] + tris["Wheels"], LOD0_TRIS + 1, "%s: LOD0 triangles" % s.id)
		assert_lt(tris["Body_LOD1"] + tris["Wheels_LOD1"], LOD1_TRIS, "%s: LOD1 triangles" % s.id)
		assert_lt(tris["Body_LOD2"], LOD2_TRIS, "%s: LOD2 triangles" % s.id)
		if FileAccess.file_exists(s.model):
			assert_lt(FileAccess.get_file_as_bytes(s.model).size(), MAX_BYTES, "%s: file size" % s.id)
		m.queue_free()

func test_draw_calls_stay_in_budget_with_every_upgrade_on() -> void:
	for s in _made():
		var v := _shown(str(s.id), RedlineUpgrades.maxed())
		for level in 3:
			assert_lt(v.draws(level), DRAWS[level] + 1, "%s: draws at LOD%d" % [s.id, level])
		v.queue_free()

func test_cars_are_full_size_and_stand_on_their_wheels() -> void:
	for s in _made():
		var m := _model(s)
		var body := (m.get_node("Body") as MeshInstance3D).get_aabb()
		_between(body.size.z, 3.8, 5.0, "%s: length" % s.id)
		_between(body.size.x, 1.75, 2.25, "%s: width over the mirrors" % s.id)
		_between(body.end.y, 1.0, 1.55, "%s: height" % s.id)
		_between(body.position.y, 0.05, 0.2, "%s: ground clearance" % s.id)
		var wheels := (m.get_node("Wheels") as MeshInstance3D).get_aabb()
		assert_near(wheels.position.y, 0.0, 0.006, "%s: the tyres touch the road" % s.id)
		for w in WHEELS:
			var hub := (m.get_node("Wheel_" + w) as Node3D).position
			_between(hub.y * 2.0, 0.58, 0.76, "%s %s: tyre diameter" % [s.id, w])
			assert_true((hub.x < 0.0) == w.ends_with("L"), "%s %s: on its side" % [s.id, w])
			assert_true((hub.z < 0.0) == w.begins_with("F"), "%s %s: on its axle" % [s.id, w])
		_between((m.get_node(^"Wheel_RL") as Node3D).position.z - (m.get_node(^"Wheel_FL") as Node3D).position.z, 2.35, 2.95, "%s: wheelbase" % s.id)
		m.queue_free()

func test_paint_changes_only_the_paint() -> void:
	for s in _made():
		var v := _shown(str(s.id))
		for level in 3:
			var body := v.lod_body(level)
			var before: Array[Material] = []
			for i in body.mesh.get_surface_count():
				before.append(body.get_surface_override_material(i))
			v.set_paint(Color(0.1, 0.2, 0.9))
			assert_near(v.body_color().b, 0.9, 0.01, "the new colour")
			for i in body.mesh.get_surface_count():
				var kind: String = body.mesh.surface_get_name(i)
				assert_true(body.get_surface_override_material(i) == before[i], "no material swapped")
				assert_eq(body.get_surface_override_material(i) == v.paint_material(), kind == "paint", "%s LOD%d %s: only the paint surface wears it" % [s.id, level, kind])
		v.queue_free()
	var a := _shown(str(_made()[0].id), {}, "0000ff")
	var b := _shown(str(_made()[0].id), {}, "00ff00")
	assert_near(a.body_color().b, 1.0, 0.01, "each car has its own paint")
	assert_near(b.body_color().b, 0.0, 0.01)
	a.queue_free()
	b.queue_free()

func test_upgrades_show() -> void:
	for s in _made():
		var stock := _shown(str(s.id))
		var full := _shown(str(s.id), RedlineUpgrades.maxed())
		assert_eq(stock.shown_upgrades(), 0, "%s: no parts when stock" % s.id)
		assert_gt(full.shown_upgrades(), 1, "%s: a wing and more at full level" % s.id)
		assert_ne(full.rim_color(), stock.rim_color(), "%s: tyre levels change the rims" % s.id)
		assert_ne(full.caliper_color(), stock.caliper_color(), "%s: brake levels change the calipers" % s.id)
		assert_eq(full.lod_body(2).get_instance_shader_parameter(&"rim_color"), full.rim_color(), "%s: far away too" % s.id)
		stock.queue_free()
		full.queue_free()

func test_a_car_without_a_model_yet_borrows_one() -> void:
	var s := RedlineCars.cars()[0].duplicate() as RedlineCarSpec
	s.model = "res://assets/models/redline/not_made_yet.glb"
	assert_true(ResourceLoader.exists(RedlineCarVisual.model_path(s)), "falls back to a finished car")

func test_every_car_can_be_shown_and_has_its_points() -> void:
	var v := _shown("brisk_rs")
	for s in RedlineCars.cars():
		v.apply_look({"car": str(s.id), "paint": "336699", "levels": {}}, 0)
		assert_eq(v.car_index, s.order, "%s: LAN index" % s.id)
		assert_gt(v.exhaust_points().size(), 0, "%s: exhausts" % s.id)
		assert_eq(v.headlight_points().size(), 2, "%s: headlights" % s.id)
		assert_true(v.hood_cam() != null, "%s: hood camera" % s.id)
		assert_eq(v.wheel_radii().size(), 4, "%s: four wheels" % s.id)
		assert_gt(v.body_aabb().size.z, 3.5, "%s: a full-size body" % s.id)
	assert_eq(v.find_children("Body", "MeshInstance3D", true, false).size(), 1, "one body at a time")
	v.queue_free()

func test_brake_lamps_light_up() -> void:
	var v := _shown(str(_made()[0].id))
	assert_near(v.lod_body(0).get_instance_shader_parameter(&"braking"), 0.0, 0.001, "off the brakes")
	v.set_braking(true)
	for level in 3:
		assert_near(v.lod_body(level).get_instance_shader_parameter(&"braking"), 1.0, 0.001, "bright while braking, LOD%d" % level)
	v.set_braking(false)
	assert_near(v.lod_body(0).get_instance_shader_parameter(&"braking"), 0.0, 0.001, "and off again")
	v.queue_free()

func test_in_a_race_the_car_has_no_kart_parts_and_its_wheels_turn() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 1, "seed": 7, "map": "harbor", "race_laps": 1},
		{1: {"name": "Tester", "look": {RedlineCars.LOOK_KEY: {"car": "falcata_v10", "paint": "2040ff"}}}})
	var car := s.karts[0] as RedlineCar
	var v := car.visual as RedlineCarVisual
	assert_true(v != null, "a REDLINE visual")
	assert_true(v.turret == null, "no gun")
	assert_eq(v.find_children("HullPlate*", "", true, false).size(), 0, "no hull plates")
	assert_near(v.body_color().b, 1.0, 0.02, "my paint")
	CombatHarness.script_local_input(s)
	s._scripted[s.local_kart_id] = InputFrame.make(1.0, 1.0)
	while not (s.mode as RaceMode).go:
		await physics_frames(1)
	var rolled := 0.0
	var last := v.wheel_turn().z
	var start := car.get_kart_position()
	var slid := v.travel()
	for i in 60:
		await physics_frames(1)
		rolled -= wrapf(v.wheel_turn().z - last, -PI, PI)
		last = v.wheel_turn().z
	assert_gt(rolled, 1.0, "the wheels roll forwards when driving off")
	assert_lt(v.wheel_turn().x, -0.2, "and steer to the right")
	assert_near(v.travel() - slid, car.get_kart_position().distance_to(start), 0.6, "the street slides through the lacquer as far as the car drives")
	assert_eq(v.lod_body(0).get_instance_shader_parameter(&"travel"), v.travel(), "and the paint is told")
	s.queue_free()

func test_your_car_stays_in_full_detail_and_rivals_switch_by_distance() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 1, "seed": 7, "map": "harbor", "race_laps": 1}, {1: {"name": "Tester"}})
	await physics_frames(2)
	var preset := GraphicsSettings.current
	for id: int in s.karts:
		var v := (s.karts[id] as RedlineCar).visual as RedlineCarVisual
		if v.is_local:
			assert_eq(v.lod_body(0).visibility_range_end, 0.0, "my car: full detail at any distance")
			assert_false(v.lod_body(1).visible or v.lod_body(2).visible, "my car: no coarse body on top")
			continue
		assert_eq(v.lod_body(1).visible, preset.car_lod_distance > 0.0, "rivals have the coarser bodies")
		if preset.car_lod_distance > 0.0:
			assert_gt(v.lod_body(0).visibility_range_end, 5.0, "full detail only close by")
			_assert_handover(v.lod_body(0), v.lod_body(1), "to the next level")
			_assert_handover(v.lod_body(1), v.lod_body(2), "to the last")
			assert_eq(v.lod_body(1).visibility_range_begin, preset.car_lod_distance * RedlineCarVisual.RULES.lod1_share, "the preset decides where")
			assert_eq(v.lod_body(2).visibility_range_end, 0.0, "the last one never disappears")
	s.queue_free()

## 2.6: a car that appears right at the switch (sent there, or the camera cut to it) had no body at all: the
## renderer starts showing a level only past its margin, so the nearer one must last that long, and give
## way (visibility parent) the moment the further one shows.
func _assert_handover(near: GeometryInstance3D, far: GeometryInstance3D, what: String) -> void:
	assert_true(near.visibility_range_end - near.visibility_range_end_margin > far.visibility_range_begin + far.visibility_range_begin_margin, "no gap %s" % what)
	assert_eq(near.get_node_or_null(near.visibility_parent), far, "one at a time %s" % what)

## 2.2.3: what a car costs in the sun's shadow map (triangles, draws) seen from this far.
func _shadow_cost(v: RedlineCarVisual, distance: float) -> Vector2i:
	var out := Vector2i.ZERO
	for n in v.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var far := mi.visibility_range_end > 0.0 and distance >= mi.visibility_range_end
		if mi.is_visible_in_tree() and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not far and distance >= mi.visibility_range_begin:
			out += Vector2i(RenderBudget.mesh_tris(mi.mesh), mi.mesh.get_surface_count())
	return out

func test_a_rivals_shadow_is_cheap_and_never_missing() -> void:
	for s in RedlineCars.cars():
		var v := RedlineCarVisual.new()
		v.preview_only = false
		add_child(v)
		v.show_car(s)
		v._apply_far_distance(GraphicsSettings.PRESETS.find("MEDIUM"))
		for d: float in [4.0, 12.0, 20.0, 40.0, 60.0]:
			var c := _shadow_cost(v, d)
			assert_true(c.x > 200, "%s casts a shadow at %d m" % [s.id, d])
			assert_true(c.x < 5000 and c.y <= 4, "%s at %d m: %d triangles in %d draws" % [s.id, d, c.x, c.y])
		v.is_local = true
		v._apply_far_distance(GraphicsSettings.PRESETS.find("MEDIUM"))
		assert_true(_shadow_cost(v, 6.0).x > 5000, "your own car keeps its fine one")
		v.free()

func test_a_rivals_wheels_get_simple_before_its_body() -> void:
	var v := RedlineCarVisual.new()
	add_child(v)
	v.show_car(RedlineCars.cars()[0])
	v._apply_far_distance(GraphicsSettings.PRESETS.find("MEDIUM"))
	assert_true(v._wheel_meshes[0].visibility_range_end < v._bodies[0].visibility_range_end)
	_assert_handover(v._wheel_meshes[0], v._wheel_meshes[1], "between the wheels")
	_assert_handover(v._wheel_meshes[1], v._bodies[2], "to the far mesh with its own")
	v.free()
