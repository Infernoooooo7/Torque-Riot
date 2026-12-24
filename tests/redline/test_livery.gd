extends TestCase
## Liveries (2.12): a pattern in a second colour and a finish for every REDLINE car, kept per car, seen in
## the garage, in races, and over Wi-Fi.

var hub: RedlineHub

func before_each() -> void:
	RedlineCareerHarness.fresh()

func after_each() -> void:
	if is_instance_valid(hub):
		hub.queue_free()
	RedlineCareerHarness.restore()

func test_a_look_from_outside_is_made_safe() -> void:
	var l := RedlineCars.sanitize_look({"car": "brisk_rs", "livery": "../x", "second": "zz", "finish": 7})
	assert_eq(l["livery"], RedlineLivery.RULES.patterns[0])
	assert_eq(l["finish"], RedlineLivery.RULES.finishes[0])
	assert_true(Color.html_is_valid(l["second"]))
	l = RedlineCars.sanitize_look({"car": "brisk_rs", "livery": "stripes", "second": "00ff00", "finish": "matte"})
	assert_eq([l["livery"], l["second"], l["finish"]], ["stripes", "00ff00", "matte"])
	assert_eq(RedlineCars.sanitize_look(l), l, "safe stays as it is")
	assert_eq(RedlineField.equal_look(l)["livery"], "stripes", "equal cars keep their own look")

func test_every_pattern_and_finish_reaches_the_paint() -> void:
	var v := RedlineCarVisual.new()
	add_child(v)
	v.setup_preview()
	var seen := {}
	for p in RedlineLivery.RULES.patterns:
		v.apply_look({"car": "falcata_v10", "paint": "2040ff", "livery": p, "second": "ffcc00", "finish": "gloss"}, 0)
		seen[v.paint_material().get_shader_parameter(&"livery")] = true
		assert_eq((v.paint_material().get_shader_parameter(&"livery_a") as Color).to_html(false), "ffcc00")
	assert_eq(seen.size(), RedlineLivery.RULES.patterns.size(), "each its own")
	var rough := {}
	for f in RedlineLivery.RULES.finishes:
		v.apply_look({"car": "falcata_v10", "paint": "2040ff", "finish": f}, 0)
		var m := v.paint_material()
		rough[[m.get_shader_parameter(&"gloss_rough"), m.get_shader_parameter(&"flake"), m.get_shader_parameter(&"pearl")]] = true
	assert_eq(rough.size(), RedlineLivery.RULES.finishes.size())
	v.apply_look({"car": "falcata_v10", "paint": "2040ff", "livery": "flash", "finish": "matte"}, 0)
	v.apply_look({"car": "brisk_rs", "paint": "2040ff", "livery": "flash", "finish": "matte"}, 0)
	assert_eq(v.paint_material().get_shader_parameter(&"livery"), RedlineLivery.shader_index("flash"), "another body, the same livery")
	v.apply_look({"car": "brisk_rs", "paint": "2040ff"}, 0)
	assert_eq(v.paint_material().get_shader_parameter(&"livery"), 0, "and off again")
	v.queue_free()

func test_it_is_kept_per_car() -> void:
	RedlineProfile.set_style("brisk_rs", {"livery": "fade", "second": "102030", "finish": "satin"})
	RedlineCareerHarness.reopen()
	var l := RedlineProfile.player_look()
	assert_eq([l["livery"], l["second"], l["finish"]], ["fade", "102030", "satin"])
	assert_eq(RedlineProfile.look("tanuki_s")["livery"], RedlineLivery.RULES.patterns[0])
	var bad: Dictionary = RedlineSave.clean({"styles": {"brisk_rs": 4, "evil": {}, "tanuki_s": {"livery": "nope"}}})["styles"]
	assert_false(bad.has("evil") or bad.has("brisk_rs"))
	assert_eq(bad["tanuki_s"]["livery"], RedlineLivery.RULES.patterns[0])

func test_rivals_wear_them_too() -> void:
	var field := RedlineField.build(900.0, 7, 5)
	assert_eq(field, RedlineField.build(900.0, 7, 5), "the same every time")
	var kinds := {}
	for s in 12:
		for l: Dictionary in RedlineField.build(900.0, 7, s):
			kinds[l["livery"]] = true
			assert_eq(RedlineCars.sanitize_look(l), l)
	assert_gt(kinds.size(), 3)

func test_the_paint_page() -> void:
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1426, 648)]:
		RedlineCareerHarness.fresh()
		var vp := SubViewport.new()
		vp.size = size
		add_child(vp)
		RedlineHub.open_tab = "paint"
		hub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
		vp.add_child(hub)
		await get_tree().process_frame
		await get_tree().process_frame
		for c: Control in UiKit.focusables(hub):
			assert_true(Rect2(Vector2.ZERO, size).encloses(c.get_global_rect()), "%s %s on the screen: %s" % [size, c.name, c.get_global_rect()])
			assert_true(c.size.y >= 47.5 and c.size.x >= 47.5, "%s: %s is large enough" % [size, c.name])
			if c is Button and not (c as Button).text.is_empty():
				assert_true(c.get_minimum_size().x <= c.size.x + 0.5, "%s: '%s' fits" % [size, (c as Button).text])
		assert_true(RedlineCareerHarness.press(hub, "Livery_twotone"))
		assert_eq(RedlineProfile.look("brisk_rs")["livery"], "twotone")
		assert_true(RedlineCareerHarness.press(hub, "Finish_matte"))
		assert_eq(RedlineProfile.look("brisk_rs")["finish"], "matte")
		var main := RedlineProfile.paint("brisk_rs")
		assert_true(RedlineCareerHarness.press(hub, "Second"))
		assert_true(RedlineCareerHarness.press(hub, "Swatch_3"))
		assert_eq(RedlineProfile.look("brisk_rs")["second"], RedlinePaintTab.COLORS[3].to_html(false), "the swatches colour the pattern now")
		assert_eq(RedlineProfile.paint("brisk_rs"), main, "and leave the car's own colour")
		assert_true(RedlineCareerHarness.press(hub, "Factory"))
		assert_eq(RedlineProfile.look("brisk_rs")["livery"], RedlineLivery.RULES.patterns[0], "factory: as it was delivered")
		vp.queue_free()
		await get_tree().process_frame
	RedlineHub.open_tab = RedlineHub.HOME
