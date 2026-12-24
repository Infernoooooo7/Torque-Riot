extends TestCase
## Graphics brief, effect 4: one sun; real shadows near, baked ones on the road beyond them.

const BAKE := preload("res://tools/gfx/bake_sun.gd")

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func test_levels_are_the_briefs() -> void:
	var set_ := GraphicsSettings.PRESETS
	var low := set_.find("LOW")
	assert_true(low.moon_shadows, "LOW casts shadows too")
	assert_eq([low.shadow_cascades, low.shadow_atlas, low.shadow_distance], [1, 1024, 30.0])
	var high := set_.find("HIGH")
	assert_eq([high.shadow_cascades, high.shadow_atlas], [2, 2048])
	for fast: bool in [false, true]:
		var reach := SunShadow.reach(high, fast)
		assert_true(reach >= 50.0 and reach <= 80.0, "HIGH reaches %.0f m" % reach)
		assert_near(SunShadow.reach(low, fast), 30.0, 0.01)
	for p: String in ["LOW", "MEDIUM", "HIGH", "ULTRA"]:
		assert_gt(float(set_.find(p).soft_shadows), 0.0, p + ": soft edges")

func _suns(a: Node) -> Array[Node]:
	return a.find_children("*", "DirectionalLight3D", true, false)

func test_one_sun_follows_the_level_in_both_games() -> void:
	var yard: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(yard)
	var track := Redline.make_arena({"track": "crown_city"})
	add_child(track)
	await physics_frames(1)
	for a: Node in [yard, track]:
		assert_eq(_suns(a).size(), 1, "one sun")
		var sun := _suns(a)[0] as DirectionalLight3D
		GraphicsSettings.set_preset("LOW")
		assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_ORTHOGONAL)
		assert_near(sun.directional_shadow_max_distance, 30.0, 0.01)
		GraphicsSettings.set_preset("HIGH")
		assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
		assert_near(sun.shadow_bias, SunShadow.values().bias, 0.0001)
		for p in a.find_children("*", "CPUParticles3D", true, false):
			assert_eq((p as GeometryInstance3D).cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: rain in the shadow map is wasted" % p.name)
	yard.free()
	track.free()

## A wet road mirrors the sun's disc, but not through clouds.
func test_clouds_hide_the_suns_glint() -> void:
	var track := Redline.make_arena({"track": "sakura_heights"})
	add_child(track)
	await physics_frames(1)
	var sun := _suns(track)[0] as DirectionalLight3D
	assert_near(sun.light_specular, 1.0, 0.001, "clear sky")
	track.set_rain(true, 0.95)
	assert_lt(sun.light_specular, 0.3, "storm")
	track.set_rain(false, 0.0)
	assert_near(sun.light_specular, 1.0, 0.001, "and back")
	track.set_fog_bank(95.0)
	assert_lt(sun.light_specular, 0.3, "fog bank")
	track.free()

func test_every_circuit_has_its_shade_baked_at_every_hour() -> void:
	for f in DirAccess.get_files_at("res://data/redline/worlds"):
		var id := f.trim_suffix(".remap").trim_suffix(".tres")
		for time: String in RedlineTime.ids():
			var tex := load(SunShadow.baked_path(id, SunShadow.hour_of(id, time))) as Texture2D
			assert_true(tex != null, "%s at %s" % [id, time])
			if tex != null:
				assert_eq(tex.get_size(), Vector2(BAKE.W, BAKE.H))

## Run tools/gfx/bake_sun.tscn again after moving what casts shadows on a circuit.
func test_baked_shade_is_still_where_the_things_stand() -> void:
	GreyboxArena.force_dressing = true
	var t := RedlineTrack.new()
	t.track_def = load("res://data/redline/tracks/red_mesa.tres")
	add_child(t)
	await physics_frames(1)
	var solid := BAKE.make_solid(t)
	await physics_frames(2)
	var img := (load(SunShadow.baked_path("red_mesa", "own")) as Texture2D).get_image()
	var dark := 0
	var agree := 0
	var lit := 0
	var agree_lit := 0
	for k in 512:
		var at := Vector2i(k * 4 + 1, 2 + (k * 5) % 12)
		var baked_light := img.get_pixelv(at).r
		if BAKE.sees_sun(t, at.x + 0.5, at.y + 0.5):
			lit += 1
			agree_lit += int(baked_light > 0.25)
		else:
			dark += 1
			agree += int(baked_light < 0.75)
	assert_gt(float(dark), 25.0, "some of the lap lies in the shade")
	assert_gt(float(agree) / maxf(dark, 1.0), 0.9, "and the baked picture knows where")
	# Headless knows the meshes, not the scattered copies: a cactus' or a pole's shade is only in the picture.
	assert_gt(float(agree_lit) / maxf(lit, 1.0), 0.95, "and where the sun is")
	solid.free()
	t.free()
