extends TestCase
## M6-04: colourblind crew palettes, UI scale, shake and flash sliders, announcer captions,
## hold-vs-toggle for Drift and Rear, reduced motion — each exists in Settings and takes effect.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5
const TMP := "user://test_access.cfg"
var _old_path: String

func before_each() -> void:
	_old_path = Prefs.save_path
	Prefs.save_path = TMP
	DirAccess.remove_absolute(TMP)
	Prefs.load_prefs()
	Prefs.apply_all()

func after_each() -> void:
	for a in Controls.ACTIONS:
		Input.action_release(a)
	DirAccess.remove_absolute(TMP)
	Prefs.save_path = _old_path
	Prefs.load_prefs()
	Prefs.apply_all()

func _access_tab() -> Screen:
	var s: Screen = load("res://src/ui/settings.tscn").instantiate()
	add_child(s)
	await get_tree().process_frame
	s.call("show_tab", "Accessibility")
	await get_tree().process_frame
	return s

func _pick(s: Screen, node: String, i: int) -> void:
	var o := s.find_child(node, true, false) as OptionButton
	o.select(i)
	o.item_selected.emit(i)

func test_settings_controls_exist() -> void:
	var s := await _access_tab()
	for n in ["Palette", "UiScale", "Shake", "Flash", "Captions", "DriftMode", "RearMode", "ReducedMotion"]:
		assert_true(s.find_child(n, true, false) != null, n)
	s.queue_free()

func test_palette_changes_crew_colours() -> void:
	var s := await _access_tab()
	var standard := CrewBrawl.team_color(0)
	_pick(s, "Palette", 1)  # high contrast
	assert_false(CrewBrawl.team_color(0).is_equal_approx(standard), "crew 1 colour changed")
	var sess := CombatHarness.session(self, {"mode": "crew_brawl", "teams": 2})
	var k := CombatHarness.kart(sess, Vector3(0, 0, LANE_Z), FACE_WEST)
	var m := sess.mode as CrewBrawl
	var body: Color = (sess.karts[k] as Kart).visual._body_mat.albedo_color
	assert_true(body.is_equal_approx(Prefs.team_colors()[m.teams[k]]), "kart painted from the chosen palette")
	var pal := Prefs.team_colors()
	for i in pal.size():
		for j in range(i + 1, pal.size()):
			assert_gt(_dist(pal[i], pal[j]), 0.3, "palette colours stay distinct")
	sess.queue_free()
	s.queue_free()

func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()

func test_ui_scale_scales_the_window_content() -> void:
	var s := await _access_tab()
	(s.find_child("UiScale", true, false) as HSlider).value = 1.25
	assert_near(get_tree().root.content_scale_factor, 1.25, 0.001)
	(s.find_child("UiScale", true, false) as HSlider).value = 1.0
	assert_near(get_tree().root.content_scale_factor, 1.0, 0.001)
	s.queue_free()

func test_shake_and_flash_sliders_reach_juice() -> void:
	var s := await _access_tab()
	(s.find_child("Shake", true, false) as HSlider).value = 0.0
	(s.find_child("Flash", true, false) as HSlider).value = 0.0
	var sess := CombatHarness.session(self, {"glass_hull": true})
	var me := sess.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var b := CombatHarness.kart(sess, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	var c := CombatHarness.kart(sess, Vector3(-20, 0, LANE_Z), FACE_WEST, "C")
	sess.create_presentation(false)
	var juice := sess.juice
	juice.camera = KartCamera.new()
	add_child(juice.camera)
	await physics_frames(3)
	var lights_before := sess.find_children("*", "OmniLight3D", true, false).size()
	sess.combat.try_hit(b, me, Vector3(10, 0, LANE_Z))  # I smash B
	sess.combat.explosion.emit(Vector3(0, 0, LANE_Z), 4.0)
	await physics_frames(1)
	await get_tree().process_frame
	assert_gt(juice.shake_left_ms, 0.0, "shake timer still runs")
	assert_eq(juice.camera.shake_offset, Vector3.ZERO, "shake 0: camera does not move")
	assert_eq(sess.find_children("*", "OmniLight3D", true, false).size(), lights_before, "flash 0: no light flashes")
	(s.find_child("Shake", true, false) as HSlider).value = 1.0
	assert_near(juice.shake_scale, 1.0, 0.001, "live update")
	await physics_frames(12)
	sess.combat.try_hit(c, me, Vector3(10, 0, LANE_Z))  # smash again, shake back on
	await physics_frames(1)
	await get_tree().process_frame
	assert_ne(juice.camera.shake_offset, Vector3.ZERO, "shake 1: camera shakes (control for the check above)")
	juice.camera.queue_free()
	sess.queue_free()
	s.queue_free()

func test_captions_toggle() -> void:
	var s := await _access_tab()
	var sess := CombatHarness.session(self)
	var hud := sess.create_presentation(false)
	(s.find_child("Captions", true, false) as CheckButton).button_pressed = false
	Audio.announce("test", "CROWN TAKEN")
	assert_eq(hud.caption.text, "", "captions off")
	(s.find_child("Captions", true, false) as CheckButton).button_pressed = true
	Audio.announce("test", "CROWN TAKEN")
	assert_eq(hud.caption.text, "CROWN TAKEN", "captions on")
	sess.queue_free()
	s.queue_free()

func test_drift_hold_vs_toggle() -> void:
	var s := await _access_tab()
	var li := LocalInput.new()
	add_child(li)
	Input.action_press("drift")
	assert_true(li.sample(1).drift, "hold: drifting while held")
	Input.action_release("drift")
	assert_false(li.sample(2).drift, "hold: stops on release")
	_pick(s, "DriftMode", 1)  # toggle
	Input.action_press("drift")
	assert_true(li.sample(3).drift, "toggle: tap starts")
	Input.action_release("drift")
	assert_true(li.sample(4).drift, "toggle: keeps drifting after release")
	Input.action_press("drift")
	assert_false(li.sample(5).drift, "toggle: next tap stops")
	Input.action_release("drift")
	assert_false(li.sample(6).drift)
	li.queue_free()
	s.queue_free()

func test_rear_hold_vs_toggle_on_touch() -> void:
	var s := await _access_tab()
	var tc := TouchControls.new()
	tc.size = Vector2(1600, 900)
	add_child(tc)
	await get_tree().process_frame
	_pick(s, "RearMode", 0)  # hold
	assert_false(tc.rear_toggle_mode, "touch follows the setting")
	var rear: Rect2 = tc.rects["rear"]
	_touch(tc, 3, rear.get_center(), true)
	var f := InputFrame.new()
	tc.merge_into(f)
	assert_true(f.rear_modifier, "hold: armed while held")
	_touch(tc, 3, rear.get_center(), false)
	f = InputFrame.new()
	tc.merge_into(f)
	assert_false(f.rear_modifier, "hold: released")
	_pick(s, "RearMode", 1)  # toggle
	assert_true(tc.rear_toggle_mode)
	_touch(tc, 3, rear.get_center(), true)
	_touch(tc, 3, rear.get_center(), false)
	f = InputFrame.new()
	tc.merge_into(f)
	assert_true(f.rear_modifier, "toggle: stays armed after release")
	tc.queue_free()
	s.queue_free()

func _touch(tc: TouchControls, idx: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = down
	tc.handle_event(e)

func test_reduced_motion_fades_without_sliding() -> void:
	var s := await _access_tab()
	(s.find_child("ReducedMotion", true, false) as CheckButton).button_pressed = true
	var c: Screen = load("res://src/ui/credits.tscn").instantiate()
	add_child(c)
	var y0 := c.frame.position.y
	await get_tree().process_frame
	assert_near(c.frame.position.y, y0, 0.01, "no slide")
	assert_lt(c.modulate.a, 1.0, "still fades in")
	c.queue_free()
	s.queue_free()
