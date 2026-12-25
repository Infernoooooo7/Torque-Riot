extends TestCase
## Graphics brief, effect 10: light inside things, without screen-space passes. Leaves take wrapped light and glow with
## the sun behind them, thin parts most; skin has a warm edge to its shade. No car has a driver to be seen, so the skin
## is that of spectators and walkers.

const PLANTS: PackedStringArray = ["redline/tree", "redline/grass", "redline/bamboo", "plant"]
const PEOPLE := "res://src/shaders/redline/crowd.gdshader"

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

func _circuit(id: String, time: String = RedlineTime.OWN) -> RedlineTrack:
	var t := Redline.make_arena({"track": id, "time": time}) as RedlineTrack
	add_child(t)
	return t

func _sun() -> Vector3:
	return Vector3(SoftLight.sent.x, SoftLight.sent.y, SoftLight.sent.z)

func test_every_plant_takes_wrapped_light_and_lets_the_sun_through() -> void:
	for f in PLANTS:
		var code := FileAccess.get_file_as_string("res://src/shaders/%s.gdshader" % f)
		assert_true(code.contains("diffuse_lambert_wrap"), f + ": light wraps round it")
		assert_true(code.contains("BACKLIGHT = through_leaf("), f + ": and comes through")
	var shared := FileAccess.get_file_as_string("res://src/shaders/leaf.gdshaderinc")
	assert_true(shared.contains("float thin"), "a mask says how thick the leaf is there")

func test_the_sun_behind_the_leaves_is_the_worlds_own() -> void:
	var a := _yard("jungle")
	assert_true(_sun().is_equal_approx(a._moon.global_basis.z.normalized()), "a yard's")
	assert_near(SoftLight.sent.w, SoftLight.values().through, 0.001)
	var before := _sun()
	a.free()
	var t := _circuit("sakura_heights", "sunset")
	assert_true(_sun().is_equal_approx(t._moon.global_basis.z.normalized()), "a circuit's, at its hour")
	assert_false(_sun().is_equal_approx(before))
	t.free()

func test_low_goes_without() -> void:
	var a := _yard("sakura")
	GraphicsSettings.set_preset("LOW")
	assert_eq(SoftLight.sent.w, 0.0, "no glow, no sums for it")
	assert_false(_sun().is_zero_approx(), "the direction stays")
	GraphicsSettings.set_preset("HIGH")
	assert_gt(SoftLight.sent.w, 0.5)
	a.free()

func test_the_jungles_ferns_are_leaves_too() -> void:
	var a := _yard("jungle")
	var ferns := a.find_child("Ferns", true, false) as MultiMeshInstance3D
	var mesh := ferns.multimesh.mesh
	for k in mesh.get_surface_count():
		assert_true(mesh.surface_get_material(k) is ShaderMaterial and (mesh.surface_get_material(k) as ShaderMaterial).shader.resource_path.ends_with("plant.gdshader"), "surface %d" % k)
	a.free()

func test_skin_has_a_warm_edge_to_its_shade() -> void:
	var code := FileAccess.get_file_as_string(PEOPLE)
	assert_true(code.contains("diffuse_lambert_wrap") and code.contains("BACKLIGHT"))
	var red := SoftLight.values().skin
	assert_true(red.r > red.g * 2.0 and red.g >= red.b, "warm")
	assert_lt(red.r, 0.5, "and subtle")
	var t := _circuit("crown_city")
	var walkers := 0
	for n in t.find_children("People*", "MultiMeshInstance3D", true, false):
		var m := (n as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0) as ShaderMaterial
		assert_eq(m.shader.resource_path, PEOPLE, "walkers have skin like the crowd's")
		walkers += 1
	assert_gt(walkers, 0)
	t.free()
