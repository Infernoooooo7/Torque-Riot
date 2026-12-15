extends TestCase
## 1.0.3: rim and brake-caliper colours in the Garage (the 0.14.2 cars have real alloys and calipers).
## Index 0 = Stock (the car's own). Part of the look: saved, sent over LAN (sanitised), varied on bots.

func after_each() -> void:
	Prefs.set_value("profile", "rim", 0)
	Prefs.set_value("profile", "caliper", 0)

func test_part_data_and_shared_materials() -> void:
	var g := Prefs.GARAGE
	assert_gt(g.rim_names.size(), 5, "a choice of rims")
	assert_eq(g.rim_names[0], "Stock")
	for a in [g.rim_colors, g.rim_metallic, g.rim_roughness]:
		assert_eq(a.size(), g.rim_names.size(), "one value per rim")
	assert_gt(g.caliper_names.size(), 5, "a choice of calipers")
	assert_eq(g.caliper_names[0], "Stock")
	assert_eq(g.caliper_colors.size(), g.caliper_names.size())
	assert_true(g.rim_material(0) == null, "stock rims keep the car's own")
	assert_true(g.caliper_material(0) == null)
	var gold := g.rim_material(4)
	assert_eq(gold.albedo_color, g.rim_colors[4])
	assert_near(gold.metallic, g.rim_metallic[4], 0.001)
	assert_true(g.rim_material(4) == gold, "one shared material per choice (every car with gold rims batches)")
	assert_eq(g.caliper_material(3).albedo_color, g.caliper_colors[3])

func test_look_carries_parts() -> void:
	var g := Prefs.GARAGE
	var clean := g.sanitize({"rim": 99, "caliper": -1})
	assert_eq(int(clean["rim"]), posmod(99, g.rim_names.size()), "clamped like the rest")
	assert_eq(int(clean["caliper"]), posmod(-1, g.caliper_names.size()))
	assert_eq(int(g.sanitize({})["rim"]), 0, "an older peer's look: stock")
	Prefs.set_value("profile", "rim", 2)
	assert_eq(int(Prefs.look()["rim"]), 2, "saved look carries the rims")
	assert_true(Prefs.look().has("caliper"))
	var kinds := {}
	for k in 8:
		kinds[g.bot_look(k)["rim"]] = true
	assert_gt(kinds.size(), 2, "bots show off different rims")

func _overrides(v: KartVisual, surface: String) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh is ArrayMesh:  # turret parts are primitive meshes (no surface names)
			continue
		for s in mi.mesh.get_surface_count():
			if KartVisual.surface_kind(mi.mesh.surface_get_name(s)) == surface:
				out.append(mi.get_surface_override_material(s))
	return out

func test_car_shows_the_chosen_parts() -> void:
	var g := Prefs.GARAGE
	var v := KartVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 2, "finish": 0, "rim": 4, "caliper": 3}, 0)
	var rims := _overrides(v, "rim")
	assert_eq(rims.size(), 4, "four wheels")
	for m in rims:
		assert_true(m == g.rim_material(4), "gold on every wheel")
	var cal := _overrides(v, "caliper")
	assert_gt(cal.size(), 0, "calipers")
	for m in cal:
		assert_true(m == g.caliper_material(3), "blue calipers")
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 2, "finish": 0, "rim": 0, "caliper": 0}, 0)
	for m in _overrides(v, "rim"):
		assert_true(m == null, "stock again")
	v.queue_free()

func test_garage_has_rim_and_caliper_pickers() -> void:
	var gs: Control = load("res://src/ui/garage.tscn").instantiate()
	add_child(gs)
	await get_tree().process_frame
	var rims := gs.find_child("Rims", true, false) as OptionButton
	var cal := gs.find_child("Calipers", true, false) as OptionButton
	assert_true(rims != null and cal != null, "both pickers")
	rims.item_selected.emit(5)
	cal.item_selected.emit(2)
	assert_eq(int(Prefs.get_value("profile", "rim")), 5)
	assert_eq(int(Prefs.get_value("profile", "caliper")), 2)
	var pv := gs.get("preview") as KartVisual
	assert_eq(int(pv.look.get("rim", -1)), 5, "turntable shows it")
	gs.queue_free()

func test_every_wheel_and_both_plates_get_their_materials() -> void:
	var v := KartVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look({"paint": 3, "decal": 0, "horn": 0, "car": 1, "finish": 0}, 0)
	var tyres := 0
	for mi: MeshInstance3D in v.find_children("Wheel*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var kind := KartVisual.surface_kind(mi.mesh.surface_get_name(s))
			if kind == "rubber":
				tyres += 1
				assert_true(mi.get_surface_override_material(s) == CarMaterials.rubber(), "%s has the tread" % mi.name)
			elif kind == "disc":
				assert_true(mi.get_surface_override_material(s) == CarMaterials.disc(), "%s has the drilled disc" % mi.name)
	assert_eq(tyres, 4, "four tyres")
	for side in ["HullPlateL", "HullPlateR"]:
		var plate := v.find_child(side, true, false) as MeshInstance3D
		assert_true(plate.get_surface_override_material(0) == v._body_mat, side + " painted like the body")
	v.queue_free()
