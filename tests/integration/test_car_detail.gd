extends TestCase
## Realism stage 3 (0.14.2): rebuilt road cars. Lathed tyres with a moulded tread (UV-mapped normal
## map), multi-spoke alloys, textured brake discs, see-through tinted glass over a modelled cockpit,
## projector headlights with LED strips, and metallic flake under the clear coat. Same node names,
## same hitbox (the kart's ball) and a per-car triangle budget so eight cars still fit on a phone.

const MAX_CAR_TRIS := 12000  ## as test_cars.gd (CAR_TRI_BUDGET); import LODs cut it further with distance
const MIN_WHEEL_TRIS := 1500  ## the old wheels were ~260 triangles
const ROAD_CARS_FROM := 1  ## index 0 is the scrap kart (its own model, tools/models/build_models.gd)

func _tris(m: Mesh, s: int) -> int:
	var a := m.surface_get_arrays(s)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	return (idx.size() if not idx.is_empty() else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3

func _surfaces(root: Node) -> Dictionary:  ## surface name -> triangles, over the whole model
	var out := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var n: String = mi.mesh.surface_get_name(s)
			out[n] = int(out.get(n, 0)) + _tris(mi.mesh, s)
	return out

func test_road_cars_have_detailed_parts_within_budget() -> void:
	var cars := Prefs.GARAGE.CARS
	for i in range(ROAD_CARS_FROM, cars.count()):
		if not cars.spec(i).is_empty():  # REDLINE's own model: its parts and budget are tests/redline/test_cars_model.gd's
			assert_eq(cars.models[i], RedlineCars.car(cars.spec(i)).model, "%s is the model checked there" % cars.ids[i])
			continue
		var root: Node = (load(cars.models[i]) as PackedScene).instantiate()
		var surf := _surfaces(root)
		for n in ["paint", "glass", "interior", "headlight", "taillight", "rubber", "rim", "disc", "caliper"]:
			assert_true(surf.has(n), "%s has a %s surface" % [cars.ids[i], n])
		var total := 0
		for n: String in surf:
			total += int(surf[n])
		assert_lt(total, MAX_CAR_TRIS, "%s within the phone budget (%d tris)" % [cars.ids[i], total])
		var wheel := root.find_child("WheelFL", true, false) as MeshInstance3D
		var wt := 0
		for s in wheel.mesh.get_surface_count():
			wt += _tris(wheel.mesh, s)
			if wheel.mesh.surface_get_name(s) == "rubber":
				var uv: PackedVector2Array = wheel.mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV]
				var span := 0.0
				for p in uv:
					span = maxf(span, p.x)
				assert_gt(span, 0.9, "%s tyre UVs wrap the whole tread (for the tread normal map)" % cars.ids[i])
		assert_gt(wt, MIN_WHEEL_TRIS, "%s wheel is a real tyre + alloy, not a cylinder (%d tris)" % [cars.ids[i], wt])
		assert_gt(int(surf["interior"]), 200, "%s has a cockpit (seats, dash, wheel)" % cars.ids[i])
		root.free()

func _override(v: KartVisual, surface: String) -> Material:
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_name(s) == surface:
				return mi.get_surface_override_material(s)
	return null

func test_shared_car_materials_are_applied() -> void:
	var v := KartVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 2, "finish": 1}, 0)
	var glass := _override(v, "glass") as StandardMaterial3D
	assert_true(glass != null and glass.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "tinted see-through glass")
	assert_lt(glass.albedo_color.a, 0.7, "you can see the cockpit")
	var rubber := _override(v, "rubber") as StandardMaterial3D
	assert_true(rubber != null and rubber.normal_enabled and rubber.normal_texture != null, "tyre tread normal map")
	var disc := _override(v, "disc") as StandardMaterial3D
	assert_true(disc != null and disc.albedo_texture != null, "drilled brake disc texture")
	assert_true(_override(v, "rubber") == CarMaterials.rubber(), "one shared tyre material for every car (batching)")
	v.queue_free()

func test_metallic_paint_has_flake_and_matte_has_none() -> void:
	var g := Prefs.GARAGE
	assert_eq(g.finish_flake.size(), g.finish_names.size(), "flake per finish")
	var v := KartVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 3, "finish": 1}, 0)
	var metallic: CarPaint = v._body_mat
	assert_true(metallic.get_shader_parameter(&"flakes") is Texture2D, "metallic: flake normal map")
	assert_gt(float(metallic.get_shader_parameter(&"flake")), 0.2, "metallic: visible flake")
	assert_false(CarPaint.SHADER.code.contains("(flakes, UV"), "flake is projected (car bodies have no unwrapped UVs)")
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 3, "finish": 2}, 0)
	assert_eq(float(v._body_mat.get_shader_parameter(&"flake")), 0.0, "matte: no flake")
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 0, "finish": 1}, 0)
	assert_true(v._body_mat.get_shader_parameter(&"panels") and v._body_mat.get_shader_parameter(&"panel_bumps") is Texture2D, "scrap kart keeps its own rusty-panel normal map")
	assert_eq(float(v._body_mat.get_shader_parameter(&"flake")), 0.0, "and no flakes on rust")
	v.queue_free()
