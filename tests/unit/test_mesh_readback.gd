extends TestCase
## 2.13.1: nothing a player does may ask the graphics chip for a mesh or a picture back: it has to finish all
## its work first. What the games used to measure at run time is baked by tools/models/bake_far.gd.

const ASKS := "surface_get_arrays|append_from\\(|\\.get_image\\(|generate_triangle_mesh|create_trimesh|create_convex|MeshDataTool"
## Only run by the bake tool and tests, or the player asked for a picture.
const MAY := {"src/kart/car_lod.gd": "bake", "src/kart/turret.gd": "bake", "src/kart/kart_visual.gd": "bake",
	"src/arena/cover_kit.gd": "bake", "src/gfx/render_budget.gd": "tests", "src/ui/photo_mode.gd": "photo",
	"src/redline/cars/beacons.gd": "bake", "src/redline/cars/materials.gd": "tests", "src/redline/world/kit.gd": "tests"}

func _files(dir: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at("res://" + dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at("res://" + dir):
		_files(dir + "/" + d, out)

func test_no_code_a_player_runs_reads_back_from_the_renderer() -> void:
	var re := RegEx.create_from_string(ASKS)
	var files := PackedStringArray()
	_files("src", files)
	assert_true(files.size() > 100, "looked everywhere")
	for f in files:
		if MAY.has(f):
			continue
		for line in FileAccess.get_file_as_string("res://" + f).split("\n"):
			var code := line.get_slice("##", 0)
			assert_true(re.search(code) == null, "%s: %s" % [f, line.strip_edges()])

func _same(a: Mesh, b: Mesh, what: String) -> void:
	assert_eq(a.get_surface_count(), b.get_surface_count(), what)
	for s in mini(a.get_surface_count(), b.get_surface_count()):
		var x := a.surface_get_arrays(s)
		var y := b.surface_get_arrays(s)
		assert_eq((x[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (y[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), what)
		assert_eq((x[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), (y[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), what)
		assert_eq(CarLod.surface_lods(a, s).size(), CarLod.surface_lods(b, s).size(), what + ": levels of detail")
	assert_true(a.get_aabb().is_equal_approx(b.get_aabb()), "%s: %s, baked %s" % [what, a.get_aabb(), b.get_aabb()])

func test_the_baked_far_cars_are_todays_cars() -> void:
	var cars := Prefs.GARAGE.CARS
	for car in cars.built_for_riot():
		assert_true(ResourceLoader.exists(CarLod.baked_path(car)), "run tools/models/bake_far.gd: " + cars.ids[car])
		_same(CarLod.build_body(car), CarLod.body_mesh(car), cars.ids[car])
		assert_true(CarLod.body_mesh(car).surface_get_material(CarLod.TRIM_SURFACE) == CarLod.material(), "the shared far material")

func test_the_baked_guns_are_todays_guns() -> void:
	var t := Turret.new()
	add_child(t)
	for f in DirAccess.get_files_at(GunLook.DIR):
		if not f.ends_with(".tres"):
			continue
		t.set_gun(StringName(f.get_basename()))
		assert_true(ResourceLoader.exists(Turret.baked_path(t.look.id)), "run tools/models/bake_far.gd: " + f)
		_same(t.build_far(), t.far_mesh(), f)
	t.queue_free()

func test_guns_stand_on_the_roofs() -> void:
	var cars := Prefs.GARAGE.CARS
	for car in cars.built_for_riot():
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": car}, 1)
		assert_true(v.turret.position.is_equal_approx(v.measure_turret()), "%s: %s, measured %s" % [cars.ids[car], v.turret.position, v.measure_turret()])
		v.queue_free()

func test_patrol_lamps_stand_on_the_roofs() -> void:
	for s in RedlineCars.cars():
		var v := RedlineCarVisual.new()
		add_child(v)
		v.setup_preview()
		v.show_car(s)
		assert_lt(s.roof.distance_to(v.measure_roof()), 0.001, "%s: %s, measured %s" % [s.id, s.roof, v.measure_roof()])
		v.queue_free()

func test_joined_shapes_equal_the_renderers() -> void:
	var st := SurfaceTool.new()
	var j := MeshJoin.new()
	for k in 3:
		var c := CylinderMesh.new()
		c.top_radius = 0.2 + 0.1 * k
		var xf := Transform3D(Basis.from_euler(Vector3(0.3 * k, 0.5, 0.1)), Vector3(k, 1, 2))
		st.append_from(c, 0, xf)
		j.add(c, xf)
	var a := st.commit()
	var b := j.commit()
	assert_true(a.get_aabb().is_equal_approx(b.get_aabb()), "%s %s" % [a.get_aabb(), b.get_aabb()])
	var x := a.surface_get_arrays(0)
	var y := b.surface_get_arrays(0)
	assert_eq((x[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), (y[Mesh.ARRAY_INDEX] as PackedInt32Array).size())
	var n1: PackedVector3Array = x[Mesh.ARRAY_NORMAL]
	var n2: PackedVector3Array = y[Mesh.ARRAY_NORMAL]
	for i in range(0, n1.size(), 7):
		assert_lt(n1[i].distance_to(n2[i]), 0.02, "normal %d" % i)
