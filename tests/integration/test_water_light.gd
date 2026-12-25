extends TestCase
## Graphics brief, effect 11: the net of light under water. Read twice from the shared noise picture, along the sun,
## the darker of both; it is sunlight, so shade hides it, and it lies only under water: RIOT's Underwater map.

const FILE := "res://src/shaders/caustics.gdshader"

func _init() -> void:
	timeout_s = 200.0

func before_each() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func _yard(id: String) -> GreyboxArena:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = id
	add_child(a)
	return a

func _surfaces(a: Node) -> int:
	var n := 0
	for g in a.find_children("*", "MeshInstance3D", true, false):
		var mesh := (g as MeshInstance3D).mesh
		for k in mesh.get_surface_count() if mesh != null else 0:
			var m := (g as MeshInstance3D).get_active_material(k)
			if m != null and m.next_pass is ShaderMaterial and (m.next_pass as ShaderMaterial).shader.resource_path == FILE:
				n += 1
				break
	return n

func test_the_net_is_two_looks_at_a_picture_along_the_sun() -> void:
	var code := FileAccess.get_file_as_string(FILE)
	assert_true(code.contains("noise_tex") and code.contains("min("), "a baked picture, twice, the darker of both")
	assert_true(code.contains("leaf_sun"), "thrown along the sun")
	assert_true(code.contains("ATTENUATION") and code.contains("LIGHT_IS_DIRECTIONAL"), "it is sunlight: gone in the shade")
	assert_false(code.contains("unshaded"))
	var v := WaterLight.values()
	assert_ne(v.size.x, v.size.y, "two scales")
	assert_ne(v.speed.x, v.speed.y, "two speeds")

func test_it_lies_on_the_floor_the_cover_and_the_land_around() -> void:
	var a := _yard("underwater")
	assert_true((a.find_child("Caustics", true, false) as Node3D).visible)
	assert_gt(_surfaces(a), 8, "coral heads and sea floor")
	a.free()

func test_only_under_water() -> void:
	for id in ["jungle", "glacier_pass"]:
		var a := _yard(id)
		assert_eq(_surfaces(a), 0, id)
		assert_true(a.find_child("Caustics", true, false) == null, id)
		a.free()

func test_silt_and_low_put_it_out_and_only_high_splits_its_colours() -> void:
	var a := _yard("underwater")
	var floor_net := a.find_child("Caustics", true, false) as MeshInstance3D
	var net := floor_net.mesh.surface_get_material(0) as ShaderMaterial
	assert_eq(net.get_shader_parameter("split"), 0.0, "MEDIUM: one look for all colours")
	a.set_fog_bank(30.0)
	assert_false(floor_net.visible, "no sun gets through a cloud of silt")
	assert_eq(_surfaces(a), 0)
	a.set_fog_bank(0.0)
	assert_true(floor_net.visible)
	GraphicsSettings.set_preset("HIGH")
	assert_gt(float(net.get_shader_parameter("split")), 0.0)
	GraphicsSettings.set_preset("LOW")
	assert_false(floor_net.visible, "LOW")
	assert_eq(_surfaces(a), 0, "LOW")
	a.free()
