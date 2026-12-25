extends TestCase
## Realism stage 2 (0.14.1): light and lens — per-map colour grading (3D LUT), lens dirt on the glow,
## softer sun shadows on HIGH+, reflection probes along circuits, contact shadows under scanned props.

func _init() -> void:
	timeout_s = 300.0

func after_each() -> void:
	GraphicsSettings.set_preset("HIGH")
	GreyboxArena.force_dressing = false

func test_neutral_grade_is_identity_and_maps_have_a_look() -> void:
	var neutral := MapTheme.new()
	var lut := LookDev.grading_lut(neutral)
	assert_true(lut is ImageTexture3D)
	assert_eq(lut.get_width(), LookDev.LUT_SIZE)
	assert_eq(lut.get_depth(), LookDev.LUT_SIZE)
	var c := LookDev.grade(Color(0.2, 0.75, 0.5), neutral)
	assert_near(c.r, 0.2, 0.001, "neutral grade: identity")
	assert_near(c.g, 0.75, 0.001)
	assert_near(c.b, 0.5, 0.001)
	var desert := LookDev.grade(Color(0.9, 0.9, 0.9), GreyboxArena.load_theme("desert"))
	assert_gt(desert.r, desert.b, "desert highlights run warm")
	var differs := 0
	for id: String in GreyboxArena.MAPS:
		var t := GreyboxArena.load_theme(id)
		if t.grade_contrast != 1.0 or t.grade_shadows != Color.WHITE or t.grade_highlights != Color.WHITE:
			differs += 1
	assert_eq(differs, GreyboxArena.MAPS.size(), "every map has its own grade")

func test_arena_environment_gets_grade_and_lens_dirt_by_preset() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.set_preset("HIGH")
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = "harbor"  # the glow, and the dirt in it, is for dark maps (graphics brief, effect 7)
	add_child(a)
	await physics_frames(1)
	assert_true(a._env.adjustment_color_correction is Texture3D, "HIGH: colour grade")
	assert_true(a._env.glow_map != null, "HIGH: lens dirt")
	GraphicsSettings.set_preset("LOW")
	await physics_frames(1)
	assert_true(a._env.glow_map == null, "LOW: no lens dirt")
	a.queue_free()

func test_soft_shadow_quality_follows_the_preset() -> void:
	GraphicsSettings.set_preset("LOW")
	assert_eq(GraphicsSettings.shadow_quality, RenderingServer.SHADOW_QUALITY_SOFT_LOW, "soft on LOW too (2.14)")
	GraphicsSettings.set_preset("ULTRA")
	assert_gt(GraphicsSettings.shadow_quality, RenderingServer.SHADOW_QUALITY_SOFT_LOW)

func test_circuits_get_probes_along_the_road_and_props_contact_shadows() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.set_preset("HIGH")
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/riot_ring.tres")
	t.theme_id = "scrapyard"
	add_child(t)
	await physics_frames(1)
	var probes := t.find_children("*", "ReflectionProbe", true, false)
	assert_gt(probes.size(), 3, "probes along the circuit (%d)" % probes.size())
	var props := t.find_child("ScannedProps", false, false)
	var shadows := props.find_child("ContactShadows", false, false) as MultiMeshInstance3D
	assert_true(shadows != null, "contact shadows under the props")
	assert_gt(shadows.multimesh.instance_count, 20)
	assert_eq((shadows.multimesh.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color, Color.BLACK, "they darken the ground")
	t.queue_free()
