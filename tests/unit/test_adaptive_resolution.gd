extends TestCase
## Owner: "optimize the game so it doesn't drop frames in ultra". High-refresh presets hold their frame
## rate by trading a little render resolution when the GPU nears the frame budget, and giving it back
## when there is headroom.

func test_scale_steps_down_when_gpu_is_near_budget() -> void:
	var budget := 1000.0 / 120.0
	var s := GraphicsSettings.next_render_scale(1.0, budget * 0.98, budget, 0.7, 1.0)
	assert_lt(s, 1.0, "over 90% of the budget: drop resolution")
	assert_gt(s, 0.89, "in small steps")

func test_scale_never_below_min_or_above_preset() -> void:
	var budget := 1000.0 / 120.0
	assert_near(GraphicsSettings.next_render_scale(0.7, budget * 2.0, budget, 0.7, 1.0), 0.7, 0.0001, "floor")
	assert_near(GraphicsSettings.next_render_scale(1.0, budget * 0.2, budget, 0.7, 1.0), 1.0, 0.0001, "ceiling = preset scale")

func test_scale_recovers_with_headroom_and_holds_in_between() -> void:
	var budget := 1000.0 / 60.0
	assert_gt(GraphicsSettings.next_render_scale(0.8, budget * 0.5, budget, 0.7, 1.0), 0.8, "headroom: sharpen again")
	assert_near(GraphicsSettings.next_render_scale(0.8, budget * 0.8, budget, 0.7, 1.0), 0.8, 0.0001, "comfortable: hold steady")

func test_presets_opt_in() -> void:
	for n in ["MEDIUM", "HIGH", "ULTRA"]:
		assert_true(GraphicsSettings.PRESETS.find(n).adaptive_resolution, n + " adapts")
	assert_false(GraphicsSettings.PRESETS.find("LOW").adaptive_resolution, "LOW is already minimal")
	assert_lt(GraphicsSettings.PRESETS.find("ULTRA").adaptive_min_scale, 1.0)

## Scenery outside the walls doesn't cast shadows: the shadow pass would draw every tree again.
func test_outside_scenery_casts_no_shadows() -> void:
	GreyboxArena.force_dressing = true
	for id in ["jungle", "winter", "desert", "galactic", "underwater"]:
		var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
		a.theme_id = id
		add_child(a)
		await get_tree().process_frame
		for n in a.find_children("*", "MultiMeshInstance3D", true, false):
			assert_eq((n as GeometryInstance3D).cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"%s/%s casts no shadow" % [id, n.name])
		a.queue_free()
	GreyboxArena.force_dressing = false

## 2.0.7: the owner's phone ran at 31 FPS. A phone that reports no GPU time used to keep its full
## resolution however slow it was; now a slow picture counts as a busy GPU, a smooth one as "leave it".
func test_no_gpu_timing_goes_by_the_frame_rate() -> void:
	assert_near(GraphicsSettings.busy_ms(7.5, 31.0), 7.5, 0.001, "a real measurement wins")
	assert_near(GraphicsSettings.busy_ms(0.0, 31.0), 1000.0 / 31.0, 0.001)
	assert_eq(GraphicsSettings.busy_ms(0.0, 59.0), 0.0, "smooth enough: nothing to learn")

func test_a_badly_slow_race_may_go_below_the_presets_floor() -> void:
	var g := GraphicsSettings
	var usual := 0.75
	assert_eq(g.floor_scale(usual, 0), usual)
	assert_eq(g.floor_scale(usual, g.RESCUE_AFTER - 1), usual, "a hitch is no reason")
	assert_eq(g.floor_scale(usual, g.RESCUE_AFTER), g.RESCUE_SCALE)
	assert_eq(g.floor_scale(0.4, g.RESCUE_AFTER), 0.4, "never raises a floor")
	var scale := 1.0
	for i in 40:  # 31 FPS, no timing: ends at the rescue floor
		scale = g.next_render_scale(scale, g.busy_ms(0.0, 31.0), 1000.0 / 60.0, g.floor_scale(usual, i), 1.0)
	assert_near(scale, g.RESCUE_SCALE, 0.001)

## 2.2.3: a race that stays slow at the softest picture gives up effects, the dear ones first.
func test_effects_go_only_when_the_picture_cannot_get_softer() -> void:
	var gs := GraphicsSettings
	var many: int = gs.RELIEF_AFTER
	assert_true(gs.relief_due(30.0, many, 0.5), "slow for long, at the floor")
	assert_false(gs.relief_due(30.0, many, 0.7), "resolution first")
	assert_false(gs.relief_due(30.0, many - 1, 0.5), "a moment is not enough")
	assert_false(gs.relief_due(8.0, many, 0.5), "the graphics chip isn't what is slow")

func test_every_step_of_relief_costs_less_and_never_touches_the_choice() -> void:
	var set_: GraphicsPresetSet = load("res://data/graphics_presets.tres")
	var ultra := set_.find("ULTRA")
	assert_true(set_.relief.size() >= 3, "several steps")
	var first := set_.relieved(ultra, 1)
	assert_true(ultra.flat_mirror and not first.flat_mirror and first.msaa == ultra.msaa, "the second picture of the world goes first")
	var second := set_.relieved(ultra, 2)
	assert_true(ultra.msaa > 0 and second.msaa == 0 and second.fxaa, "then edge smoothing")
	var last := set_.relieved(ultra, 99)
	assert_false(last.moon_shadows, "the sun's shadows go last")
	assert_true(last.blob_shadows, "and cars still stand on something")
	assert_false(last.glow)
	assert_true(ultra.glow and ultra.moon_shadows, "the preset itself is unchanged")
	for step: Dictionary in set_.relief:
		for key: String in step:
			assert_true(key in ultra, "a real setting: " + key)

## The owner's graphics brief: "reduce in this order: ..., fog cards, bloom passes, shadow distance".
func test_a_slow_race_gives_effects_up_in_the_briefs_order() -> void:
	var set_: GraphicsPresetSet = load("res://data/graphics_presets.tres")
	var at := {}
	for k in set_.relief.size():
		for key: String in set_.relief[k]:
			if not at.has(key):
				at[key] = k
	assert_lt(at["flat_mirror"], at["fog_cards"], "the planar mirror before fog cards")
	assert_lt(at["fog_cards"], at["glow"], "fog cards before bloom")
	assert_lt(at["glow"], at["shadow_distance"], "bloom before the shadows get shorter")
	assert_lt(at["shadow_distance"], at["moon_shadows"], "shorter before none at all")

func test_choosing_again_brings_everything_back() -> void:
	var gs := GraphicsSettings
	var was: String = gs.preset_name
	var over: Dictionary = gs.overrides.duplicate()
	var path: String = gs.save_path
	gs.save_path = "user://test_relief.cfg"
	gs.set_preset("HIGH")
	gs.relieve()
	assert_eq(gs.relief, 1)
	assert_false(gs.current.flat_mirror)
	gs.relieve()
	assert_eq(gs.relief, 2)
	assert_eq(gs.current.msaa, 0)
	assert_true(gs.effective().msaa > 0, "the player's own choice still stands")
	gs.set_preset("MEDIUM")
	gs.relieve()
	assert_eq(gs.relief, 2, "MEDIUM has no such mirror: that step would help nobody")
	assert_eq(gs.current.msaa, 0)
	gs.set_preset("HIGH")
	assert_eq(gs.relief, 0)
	assert_true(gs.current.msaa > 0)
	gs.save_path = path
	gs.preset_name = was
	gs.overrides = over
	gs.apply()
	DirAccess.remove_absolute("user://test_relief.cfg")

## Notes how often the engine would have to build every pipeline anew.
class Counting extends "res://src/autoload/graphics_settings.gd":
	var rebuilds: int = 0

	func _filter_shadows(quality: int) -> void:
		rebuilds += 1
		super._filter_shadows(quality)

## Setting the sun shadow's filter makes Godot 4.7.2 throw every pipeline away, even when it is the same filter.
func test_the_same_graphics_again_rebuild_nothing() -> void:
	var gs := Counting.new()
	gs.save_path = "user://test_rebuild.cfg"
	add_child(gs)
	gs.preset_name = "HIGH"
	gs.apply()
	var before := gs.rebuilds
	gs.apply()
	gs.apply()
	assert_eq(gs.rebuilds, before, "nothing has changed")
	gs.preset_name = "LOW"
	gs.apply()
	assert_eq(gs.rebuilds, before + 1, "another filter")
	# what is kept from match to match stays in the phone's memory: with too much of it all goes, between two screens
	gs.sweep_pipelines(gs.MOST_PIPELINES)
	assert_eq(gs.rebuilds, before + 1, "a few maps' worth is fine")
	gs.sweep_pipelines(gs.MOST_PIPELINES + 1)
	assert_eq(gs.rebuilds, before + 2, "too many")
	gs.free()
	GraphicsSettings.shadow_quality = -1  # the engine has LOW's now
	GraphicsSettings.apply()

## A phone that can't keep up must not be stopped altogether for a second on top of it: what needs every pipeline
## built anew waits until this match is over.
func test_what_a_race_gives_up_never_makes_it_stand_still() -> void:
	var gs := GraphicsSettings
	var was: String = gs.preset_name
	var tests := get_tree().current_scene
	var race := Node.new()
	get_tree().root.add_child(race)
	get_tree().current_scene = race
	gs.preset_name = "HIGH"
	gs.apply()
	var vp := get_viewport()
	var smooth := vp.msaa_3d
	var filter: int = gs.shadow_quality
	assert_true(smooth != Viewport.MSAA_DISABLED, "HIGH smooths edges")
	for i in gs.PRESETS.relief.size():
		gs.relieve()
	assert_false(gs.current.glow, "bloom is off at once")
	assert_eq(vp.msaa_3d, smooth, "edge smoothing stays while the race runs")
	assert_eq(gs.shadow_quality, filter, "and so does the shadows' filter")
	race.free()
	assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED, "the next screen opens without")
	assert_eq(gs.shadow_quality, RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	get_tree().current_scene = tests
	gs.relief = 0
	gs.preset_name = was
	gs.apply()

## Each step must do something there and then.
func test_no_step_of_relief_is_only_for_later() -> void:
	var gs := GraphicsSettings
	for step: Dictionary in gs.PRESETS.relief:
		assert_true(step.keys().any(func(key: String) -> bool: return not key in gs.NEEDS_NEW_PIPELINES), "%s" % step)
