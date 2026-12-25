extends TestCase
## M5-06: HDRI sky, moonlight, sodium floodlights, reflection probe, fog, fog cards, rain; parts
## scale with the graphics preset; wet floor shader present.

func before_each() -> void:
	GraphicsSettings.save_path = "user://test_arena_settings.cfg"
	GreyboxArena.force_dressing = true

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.save_path = GraphicsSettings.SAVE_PATH
	DirAccess.remove_absolute("user://test_arena_settings.cfg")
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.overrides.clear()
	GraphicsSettings.apply()

func _arena() -> GreyboxArena:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(a)
	return a

func test_lighting_rig_present() -> void:
	var a := _arena()
	var env: Environment = a._env
	assert_eq(env.background_mode, Environment.BG_SKY)
	assert_true((env.sky.sky_material as ShaderMaterial).shader.resource_path.ends_with("redline/sky_night.gdshader"), "REDLINE's night sky (2.1)")
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_ACES, "ACES since 2.14 (graphics brief, effect 1)")
	assert_true(env.fog_enabled, "height/depth fog")
	assert_true(a._moon != null and a._moon.light_color.b > a._moon.light_color.r, "cool moonlight")
	assert_eq(a._floodlights.size(), 4)
	for f in a._floodlights:
		assert_true((f as Light3D).light_color.r > (f as Light3D).light_color.b, "sodium orange")
	assert_eq(a.find_children("*", "ReflectionProbe", true, false).size(), 1, "reflection probe")
	assert_true(a._floor_mat is ShaderMaterial and (a._floor_mat as ShaderMaterial).shader.resource_path.ends_with("redline/yard.gdshader"))
	var cards := 0  # drawn together since 2.16 (Mist.ring)
	for f in a._fog_cards:
		cards += (f.get_meta("xforms") as Array).size()
	assert_gt(float(cards), 5.0, "fog cards")

func test_preset_scaling() -> void:
	var a := _arena()
	GraphicsSettings.set_preset("LOW")
	assert_true(a._moon.shadow_enabled, "LOW: one short cascade (2.14)")
	assert_eq(a._moon.directional_shadow_mode, DirectionalLight3D.SHADOW_ORTHOGONAL)
	assert_false((a._fog_cards[0] as Node3D).visible, "LOW: no fog cards")
	assert_false((a._cones[0] as Node3D).visible, "LOW: no light shafts")
	var low_rain := a._rain.amount
	GraphicsSettings.set_preset("ULTRA")
	assert_true(a._moon.shadow_enabled)
	assert_true((a._fog_cards[0] as Node3D).visible)
	assert_true((a._floodlights[0] as Light3D).shadow_enabled, "ULTRA: floodlight shadows")
	assert_gt(float(a._rain.amount), float(low_rain), "more rain on ULTRA")
