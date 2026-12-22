extends TestCase
## The REDLINE car models (tools/blender/) keep the contract in docs/redline/CONTRACT.md, "Car model", and
## RedlineCarVisual shows them: paint, upgrades, wheels at their true size, levels of detail, no kart parts.

const SURFACES: Array[String] = ["paint", "paint2", "glass", "carbon", "trim", "chrome", "rim", "tyre", "disc", "caliper",
	"interior", "light_head", "light_tail", "light_drl", "grille", "plate"]
const WHEELS: Array[String] = ["FL", "FR", "RL", "RR"]
const LOD0_TRIS := 45000
const LOD1_TRIS := 13000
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
	assert_gt(_made().size(), 0, "at least one car is made")
	for s in _made():
		var m := _model(s)
		for n: String in ["Body", "Body_LOD1", "Body_LOD2", "Exhaust_0", "Nitro_0", "Headlight_L", "Headlight_R", "Taillight_L", "Taillight_R", "Hood_Cam", "Driver_Cam"]:
			assert_true(m.has_node(n), "%s: node %s" % [s.id, n])
		for w in WHEELS:
			assert_true(m.has_node("Wheel_" + w) and m.has_node("Brake_" + w), "%s: wheel and brake %s" % [s.id, w])
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var kind := RedlineMaterials.kind_of(mi.mesh, i)
				assert_true(SURFACES.has(kind), "%s %s: surface '%s' is in the contract" % [s.id, mi.name, kind])
		var body := m.get_node("Body") as MeshInstance3D
		var kinds: Array[String] = []
		for i in body.mesh.get_surface_count():
			kinds.append(RedlineMaterials.kind_of(body.mesh, i))
		for k: String in ["paint", "glass", "light_tail", "light_head", "interior", "trim"]:
			assert_true(kinds.has(k), "%s: the body has %s" % [s.id, k])
		m.queue_free()

func test_triangle_surface_and_file_budgets() -> void:
	for s in _made():
		var m := _model(s)
		var full := _tris(m.get_node("Body") as MeshInstance3D)
		for w in WHEELS:
			full += _tris(m.get_node("Wheel_" + w) as MeshInstance3D) + _tris(m.get_node("Brake_" + w) as MeshInstance3D)
		assert_lt(full, LOD0_TRIS + 1, "%s: LOD0 triangles" % s.id)
		assert_lt((m.get_node("Body") as MeshInstance3D).mesh.get_surface_count(), 11, "%s: body surfaces" % s.id)
		assert_lt(_tris(m.get_node("Body_LOD1") as MeshInstance3D), LOD1_TRIS, "%s: LOD1 triangles" % s.id)
		assert_lt(_tris(m.get_node("Body_LOD2") as MeshInstance3D), LOD2_TRIS, "%s: LOD2 triangles" % s.id)
		assert_lt((m.get_node("Body_LOD2") as MeshInstance3D).mesh.get_surface_count(), 4, "%s: far draws" % s.id)
		if FileAccess.file_exists(s.model):
			assert_lt(FileAccess.get_file_as_bytes(s.model).size(), MAX_BYTES, "%s: file size" % s.id)
		m.queue_free()

func test_cars_are_full_size_and_stand_on_their_wheels() -> void:
	for s in _made():
		var m := _model(s)
		var body := (m.get_node("Body") as MeshInstance3D).get_aabb()
		_between(body.size.z, 3.8, 5.0, "%s: length" % s.id)
		_between(body.size.x, 1.75, 2.25, "%s: width over the mirrors" % s.id)
		_between(body.end.y, 1.0, 1.55, "%s: height" % s.id)
		_between(body.position.y, 0.05, 0.2, "%s: ground clearance" % s.id)
		var base := 0.0
		for w in WHEELS:
			var mi := m.get_node("Wheel_" + w) as MeshInstance3D
			var box := mi.transform * mi.get_aabb()
			assert_near(box.position.y, 0.0, 0.006, "%s %s: touches the road" % [s.id, w])
			_between(box.size.y, 0.58, 0.76, "%s %s: tyre diameter" % [s.id, w])
			assert_true((mi.position.x < 0.0) == w.ends_with("L"), "%s %s: on its side" % [s.id, w])
			base += absf(mi.position.z) * 0.5
		_between(base, 2.35, 2.95, "%s: wheelbase" % s.id)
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
				var kind := body.mesh.surface_get_material(i).resource_name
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
	v.set_braking(true)
	assert_gt(v.taillight_materials().size(), 0, "tail lamps found")
	for m in v.taillight_materials():
		assert_true(m == RedlineMaterials.shared("light_brake"), "bright while braking")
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
	var spun := false
	var before := v.wheel_basis(2)
	CombatHarness.script_local_input(s)
	s._scripted[s.local_kart_id] = InputFrame.make(1.0)
	while not (s.mode as RaceMode).go:
		await physics_frames(1)
	for i in 60:
		await physics_frames(1)
		spun = spun or not v.wheel_basis(2).is_equal_approx(before)
	assert_true(spun, "the wheels roll when driving off")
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
			assert_near(v.lod_body(1).visibility_range_begin, v.lod_body(0).visibility_range_end, 0.01, "no gap to the next level")
			assert_near(v.lod_body(2).visibility_range_begin, v.lod_body(1).visibility_range_end, 0.01, "nor to the last")
			assert_eq(v.lod_body(2).visibility_range_end, 0.0, "the last one never disappears")
	s.queue_free()
