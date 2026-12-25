extends TestCase
## Regression tests for the M5 review findings: preset fields that must reach their consumers,
## own-kart headlight shadows, light shafts pointing the right way, benchmark args, height fog,
## rain wetness on the real floor shader.

const TMP := "user://test_m5_review_settings.cfg"

func before_each() -> void:
	GraphicsSettings.save_path = TMP
	GreyboxArena.force_dressing = true

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.save_path = GraphicsSettings.SAVE_PATH
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.overrides.clear()
	GraphicsSettings.apply()
	DirAccess.remove_absolute(TMP)

func _arena() -> GreyboxArena:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(a)
	return a

func _practice() -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "scrap_brawl", "bots": 2, "seed": 5}, {1: {"name": "Me"}})
	return s

func test_own_kart_headlight_shadow_follows_preset() -> void:
	var s := _practice()
	var me: Kart = s.karts[s.local_kart_id]
	var rival: Kart = s.karts[(s.local_kart_id + 1) % s.karts.size()]
	var my_light := me.visual.find_child("Headlight", true, false) as SpotLight3D
	var rival_light := rival.visual.find_child("Headlight", true, false) as SpotLight3D
	GraphicsSettings.set_preset("HIGH")
	assert_true(me.visual.is_local, "own kart marked local")
	assert_true(my_light.shadow_enabled, "HIGH: own headlight casts shadows")
	assert_false(rival_light.shadow_enabled, "never on rivals")
	assert_true(rival_light.visible, "HIGH: rival headlights on")
	GraphicsSettings.set_preset("MEDIUM")
	assert_false(my_light.shadow_enabled)
	assert_true(my_light.visible, "own headlight always on")
	assert_false(rival_light.visible, "MEDIUM: rival headlights off (8 spot lights per mesh on Mobile)")
	s.queue_free()

## 2.15 (graphics brief): on every level, not only where the moon casts no shadow (more: test_occlusion).
func test_blob_shadow_on_every_preset() -> void:
	var s := _practice()
	var k: Kart = s.karts[s.local_kart_id]
	GraphicsSettings.set_preset("LOW")
	assert_true(k.visual.ground_shadow().visible, "LOW: soft shadow under the car")
	GraphicsSettings.set_preset("MEDIUM")
	assert_true(k.visual.ground_shadow().visible, "MEDIUM: as well")
	s.queue_free()

func test_reflection_probe_follows_preset() -> void:
	var a := _arena()
	GraphicsSettings.set_preset("LOW")
	assert_false(a.probe.visible, "LOW: no reflection probe")
	GraphicsSettings.set_preset("MEDIUM")
	assert_true(a.probe.visible)

func test_particle_pool_scales_with_preset() -> void:
	var pool := ParticlePool.new(2)
	add_child(pool)
	GraphicsSettings.set_preset("LOW")
	pool.burst(Vector3.ZERO, Color.WHITE)
	var low := (pool.get_child(0) as CPUParticles3D).amount
	GraphicsSettings.set_preset("ULTRA")
	pool.burst(Vector3.ZERO, Color.WHITE)
	var ultra := (pool.get_child(1) as CPUParticles3D).amount
	assert_lt(float(low), float(ultra), "LOW bursts use fewer particles")
	pool.queue_free()

func test_camera_fx_follow_preset_rain_and_speed() -> void:
	var s := _practice()
	var k: Kart = s.karts[s.local_kart_id]
	var fx := CameraFx.new()
	add_child(fx)
	fx.setup(k, s.arena)
	GraphicsSettings.set_preset("ULTRA")
	s.arena.set_rain(true, 1.0)
	assert_true(fx.wanted()["rain"], "ULTRA + rain: camera rain streaks")
	GraphicsSettings.set_preset("MEDIUM")
	assert_false(fx.wanted()["rain"], "MEDIUM: none")
	s.arena.set_rain(false, 0.0)
	GraphicsSettings.set_preset("ULTRA")
	assert_false(fx.wanted()["rain"], "no rain, no streaks")
	assert_false(fx.wanted()["lines"], "standing still: no speed lines")
	k.apply_boost(1)
	assert_true(fx.wanted()["lines"], "boosting on ULTRA: speed lines")
	fx.queue_free()
	s.queue_free()

func test_light_shaft_widens_towards_the_ground() -> void:
	var a := _arena()
	for c: Node3D in a._cones:
		var mi := c as MeshInstance3D
		var cyl := mi.mesh as CylinderMesh
		var narrow := mi.global_transform * Vector3(0, cyl.height * 0.5, 0)  # top_radius end
		var wide := mi.global_transform * Vector3(0, -cyl.height * 0.5, 0)
		assert_lt(cyl.top_radius, cyl.bottom_radius)
		assert_gt(narrow.y, wide.y, "narrow end up at the lamp, wide end towards the ground")

func test_height_fog_and_rain_wets_floor_shader() -> void:
	var a := _arena()
	assert_gt(a._env.fog_height_density, 0.0, "height fog set")
	a.set_rain(true, 0.9)
	assert_near(float((a._floor_mat as ShaderMaterial).get_shader_parameter("wetness")), 0.9, 0.001,
		"rain drives the floor shader, not only a variable")

func test_benchmark_args_space_form() -> void:
	var o := LanTestAgent.parse_args(PackedStringArray(["--benchmark", "--preset", "low", "--quit"]))
	assert_eq(o.get("preset"), "low")
	assert_eq(o.get("benchmark"), "1")
	assert_eq(o.get("quit"), "1")
	var o2 := LanTestAgent.parse_args(PackedStringArray(["--preset=high", "--server"]))
	assert_eq(o2.get("preset"), "high")
	assert_eq(o2.get("server"), "1")

func test_benchmark_ignores_and_restores_custom_overrides() -> void:
	GraphicsSettings.set_preset("HIGH")
	GraphicsSettings.set_override("render_scale", 0.5)
	var b: Benchmark = load("res://src/main/benchmark.tscn").instantiate()
	b.duration = 0.3
	add_child(b)
	assert_near(GraphicsSettings.current.render_scale, GraphicsSettings.PRESETS.find(b.preset).render_scale, 0.001,
		"benchmark measures the plain preset")
	var t0 := Time.get_ticks_msec()
	while b.result.is_empty() and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	assert_false(b.result.is_empty(), "finished")
	assert_near(GraphicsSettings.current.render_scale, 0.5, 0.001, "custom override restored")
	assert_true(b.find_child("Back", true, false) != null, "a way back to the menu")
	b.queue_free()
