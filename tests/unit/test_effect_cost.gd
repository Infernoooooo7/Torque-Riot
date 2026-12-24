extends TestCase
## Graphics brief: the on-phone cost test. Headless has no GPU, so only the sums and the clean-up are checked here.

func _init() -> void:
	timeout_s = 300.0

func test_one_hitch_does_not_count() -> void:
	var off := PackedFloat32Array([5.0, 5.0, 90.0, 5.0, 5.0])
	var on := PackedFloat32Array([6.0, 6.0, 6.0, 6.0, 70.0])
	var r := EffectCost.compare("x", [off, on], [on, off])
	assert_near(float(r.cost_ms), 1.0, 0.001)
	assert_true(r.gpu)

func test_falls_back_to_frame_time_without_a_gpu_clock() -> void:
	var none := PackedFloat32Array([0.0, 0.0, 0.0])
	var r := EffectCost.compare("x", [none, none], [PackedFloat32Array([10.0]), PackedFloat32Array([12.5])])
	assert_near(float(r.cost_ms), 2.5, 0.001)
	assert_false(r.gpu)

func test_every_line_names_a_real_setting() -> void:
	var p := GraphicsSettings.PRESETS.find("HIGH")
	for effect: String in EffectCost.EFFECTS:
		var def: Array = EffectCost.EFFECTS[effect]
		assert_true(def[0] in p, "%s: %s" % [effect, def[0]])
		assert_ne(def[1], def[2], effect)

func test_run_leaves_the_players_settings_alone() -> void:
	GraphicsSettings.overrides = {"render_scale": 0.65}
	GraphicsSettings.apply()
	EffectCost.game = "redline"
	var c: EffectCost = load("res://src/main/effect_cost.tscn").instantiate()
	c.rounds = 1
	add_child(c)
	var rows: Array = await c.finished
	assert_eq(rows.size(), EffectCost.EFFECTS.size())
	assert_eq(GraphicsSettings.overrides, {"render_scale": 0.65})
	assert_eq(EffectCost.last_report.size(), rows.size() + 1, "goes into the phone report")
	c.queue_free()
	GraphicsSettings.overrides.clear()
	GraphicsSettings.apply()
	EffectCost.last_report = []
