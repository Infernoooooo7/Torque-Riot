extends TestCase
## 0.13.1: paint finishes (Gloss, Metallic, Matte, Chrome) and four more paints in the Garage; the
## finish is part of the look (saved, sent over LAN, sanitised) and changes the car paint's material.

func after_each() -> void:
	Prefs.set_value("profile", "finish", 0)

func test_finish_data_and_sanitising() -> void:
	var g := Prefs.GARAGE
	assert_eq(g.finish_names, ["Gloss", "Metallic", "Matte", "Chrome"] as Array[String])
	assert_eq(g.finish_metallic.size(), g.finish_names.size())
	assert_eq(g.finish_roughness.size(), g.finish_names.size())
	assert_eq(g.finish_clearcoat.size(), g.finish_names.size())
	assert_gt(g.paints.size(), 11, "more paints")
	assert_eq(g.paints.size(), g.paint_names.size())
	assert_eq(int(g.sanitize({"finish": 99})["finish"]), 99 % g.finish_names.size(), "clamped like the rest")
	assert_true(g.sanitize({}).has("finish"))
	assert_true(Prefs.look().has("finish"), "saved look carries the finish")

func test_finish_changes_the_paint_material() -> void:
	var v := KartVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 0, "finish": 3}, 0)
	var chrome: CarPaint = v._body_mat
	assert_gt(chrome.metallic, 0.9, "chrome: fully metallic")
	assert_lt(chrome.roughness, 0.15, "chrome: mirror-like")
	v.apply_look({"paint": 1, "decal": 0, "horn": 0, "car": 0, "finish": 2}, 0)
	var matte: CarPaint = v._body_mat
	assert_gt(matte.roughness, 0.6, "matte: rough")
	assert_eq(matte.clearcoat, 0.0, "matte: no clear coat")
	assert_eq(float(matte.get_shader_parameter(&"coat")), 0.0, "and the shader knows")
	assert_near(float(matte.get_shader_parameter(&"roughness")), matte.roughness, 0.001)
	v.queue_free()

func test_garage_has_a_finish_picker() -> void:
	var gs: Control = load("res://src/ui/garage.tscn").instantiate()
	add_child(gs)
	await get_tree().process_frame
	var pick := gs.find_child("Finish", true, false) as OptionButton
	assert_true(pick != null, "finish picker")
	pick.item_selected.emit(1)
	assert_eq(int(Prefs.get_value("profile", "finish")), 1)
	gs.queue_free()
