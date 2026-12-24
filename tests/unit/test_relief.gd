extends TestCase
## Graphics brief, effect 3: normal maps the right way round, at a sane strength, with a fine layer near the car.

const GROUND := ["res://src/shaders/redline/road.gdshader", "res://src/shaders/redline/yard.gdshader",
	"res://src/shaders/race_road.gdshader", "res://src/shaders/wet_asphalt.gdshader"]

func after_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func test_ground_relief_lies_the_way_its_picture_does() -> void:
	# The picture is laid by the compass; lit along the road's own direction the bumps were wrong on every bend.
	for path: String in GROUND:
		var code := FileAccess.get_file_as_string(path)
		assert_false(code.contains("NORMAL_MAP"), path + ": the mesh's tangents run along the road, the picture doesn't")
		assert_true(code.contains("ground_normal("), path)

func test_strengths_and_reach_are_the_briefs() -> void:
	var v := SurfaceValues.shared()
	for s: float in [v.relief, v.fine_relief, CarMaterials.TREAD_DEPTH]:
		assert_true(s >= 0.5 and s <= 1.0, str(s))
	assert_true(v.fine_until <= 15.0, "asphalt's fine layer is gone by 15 m")
	assert_false(FileAccess.get_file_as_string(GROUND[0]).contains("RELIEF = 1.7"))

func test_every_normal_map_is_imported_as_one() -> void:
	var seen := 0
	for slug in DirAccess.get_directories_at("res://assets/textures"):
		for f in DirAccess.get_files_at("res://assets/textures/" + slug):
			if f.ends_with("normal.jpg.import") or f.ends_with("normal.png.import"):
				var cfg := ConfigFile.new()
				cfg.load("res://assets/textures/%s/%s" % [slug, f])
				assert_eq(int(cfg.get_value("params", "compress/mode")), 2, f + ": compressed for the phone")
				assert_eq(int(cfg.get_value("params", "compress/normal_map")), 1, f + ": linear, two precise channels")
				assert_true(bool(cfg.get_value("params", "mipmaps/generate")), f)
				assert_false(bool(cfg.get_value("params", "process/normal_map_invert_y", false)), f + ": green is up, as Godot wants")
				seen += 1
	assert_gt(float(seen), 18.0)

func test_levels() -> void:
	for step: Array in [["LOW", 1], ["MEDIUM", 2], ["HIGH", 2], ["ULTRA", 2]]:
		assert_eq(GraphicsSettings.PRESETS.find(step[0]).normal_detail, step[1], step[0])
	for step: Array in [[0, false, false], [1, true, false], [2, true, true]]:
		GraphicsSettings.set_override("normal_detail", step[0])
		assert_eq(SurfaceValues.sent_relief.x > 0.0, step[1], "relief at %d" % step[0])
		assert_eq(SurfaceValues.sent_relief.y > 0.0, step[2], "fine layer at %d" % step[0])
		assert_eq(SurfaceValues.sent_relief.w > 0.0, step[2], "lacquer at %d" % step[0])

func test_barriers_have_relief() -> void:
	assert_true(FileAccess.get_file_as_string("res://src/shaders/redline/strip.gdshader").contains("normal_tex"))

## Smoothed across its edges, a flat plate shades like a balloon.
func test_flat_plates_are_lit_flat() -> void:
	for id: String in ["scrap_kart", "shipping_container", "gantry_crane", "floodlight_tower"]:
		var root := (load("res://assets/models/%s.glb" % id) as PackedScene).instantiate()
		var worst := 1.0
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var a := mi.mesh.surface_get_arrays(i)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				var ind: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for t in range(0, ind.size(), 3):
					var face := (v[ind[t + 2]] - v[ind[t]]).cross(v[ind[t + 1]] - v[ind[t]]).normalized()
					if face != Vector3.ZERO:
						for k in 3:
							worst = minf(worst, face.dot(n[ind[t + k]]))
		assert_gt(worst, 0.7, "%s: normals lean at most 45 degrees off their face" % id)
		root.free()

## The tread belongs on the tread, not across the side of the wheel.
func test_tyre_sides_have_no_tread() -> void:
	var tread := Vector2(0.29, 0.71)  # build_car_textures.gd: the tread and its shoulders
	for id: String in ["scrap_kart", "cars/nordvind", "cars/bulldog"]:
		var root := (load("res://assets/models/%s.glb" % id) as PackedScene).instantiate()
		var tyre := root.find_child("WheelFR", true, false) as MeshInstance3D
		var a := tyre.mesh.surface_get_arrays(_surface(tyre.mesh, "rubber"))
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var ind: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var sides := 0
		for t in range(0, ind.size(), 3):
			var face := (v[ind[t + 2]] - v[ind[t]]).cross(v[ind[t + 1]] - v[ind[t]]).normalized()
			if absf(face.x) > 0.8:
				var at := (uv[ind[t]].y + uv[ind[t + 1]].y + uv[ind[t + 2]].y) / 3.0
				assert_true(at < tread.x or at > tread.y, "%s: side of the tyre at %.2f of the picture" % [id, at])
				sides += 1
		assert_gt(sides, 0, "%s: the tyre has sides" % id)
		root.free()

func _surface(m: Mesh, kind: String) -> int:
	for i in m.get_surface_count():
		if KartVisual.surface_kind(m.surface_get_name(i)) == kind:
			return i
	return -1
