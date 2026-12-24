extends TestCase
## Graphics brief, effect 1: one ACES curve in both games, fixed exposure per map, the HUD outside it.

const TMP := "user://test_film_tone.cfg"

func before_each() -> void:
	GraphicsSettings.save_path = TMP

func after_each() -> void:
	GraphicsSettings.save_path = GraphicsSettings.SAVE_PATH
	DirAccess.remove_absolute(TMP)
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func _env(exposure: float) -> Environment:
	var env := Environment.new()
	FilmTone.dress(env, exposure, 1.1, 1.15)
	return env

func test_every_preset_uses_aces() -> void:
	for p: GraphicsPreset in GraphicsSettings.PRESETS.presets:
		assert_true(p.aces, p.name)

func test_exposure_is_the_maps_own_and_fixed() -> void:
	var a := _env(1.0)
	var b := _env(1.3)
	assert_eq(a.tonemap_mode, Environment.TONE_MAPPER_ACES)
	assert_near(b.tonemap_exposure / a.tonemap_exposure, 1.3, 0.001)
	assert_near(a.tonemap_exposure, FilmTone.values().gain, 0.001)

func test_brightest_buffer_value_is_white() -> void:
	for e: float in [0.98, 1.35]:
		var env := _env(e)
		assert_near(env.tonemap_white, env.tonemap_exposure * FilmTone.RANGE, 0.001)

func test_old_look_comes_back_unchanged() -> void:
	GraphicsSettings.set_override("aces", false)
	var env := _env(1.2)
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX)
	assert_near(env.tonemap_exposure, 1.2, 0.001)
	assert_near(env.adjustment_contrast, 1.1, 0.001)

func test_night_race_exposes_on_top_of_the_map() -> void:
	var env := _env(1.0)
	FilmTone.expose(env, 1.5)
	assert_near(env.tonemap_exposure, 1.5 * FilmTone.values().gain, 0.001)
	assert_near(env.tonemap_white, env.tonemap_exposure * FilmTone.RANGE, 0.001)

func test_toe_lifts_shadows_and_leaves_the_rest() -> void:
	var toe := FilmTone.values().toe
	assert_near(LookDev.lift(0.0, toe), 0.0, 0.0001, "black stays black")
	assert_gt(LookDev.lift(0.1, toe), 0.1, "tunnels open up")
	assert_near(LookDev.lift(0.6, toe), 0.6, 0.0001)
	var last := -1.0
	for k in 101:
		var v := LookDev.lift(k / 100.0, toe)
		assert_true(v >= last, "never folds back at %d" % k)
		last = v

func test_interface_is_outside_the_curve() -> void:
	assert_false(bool(ProjectSettings.get_setting("rendering/viewport/hdr_2d", false)), "2D is drawn after the tone curve")
