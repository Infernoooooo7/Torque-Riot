extends TestCase
## 2.1.1 (owner, on the phone: after any mode there was no way back to the menu). Every mode is finished
## in the real match scene on a phone-shaped screen with touch controls, then left with nothing but thumb
## taps on what is on the screen: finish card, results, menu.

const MATCH := "res://src/main/drive_test.tscn"
const RIOT := "res://src/ui/main_menu.tscn"
const PHONE := Vector2i(1426, 648)  ## UI units of a 2800 x 1272 phone
const BIG_TEXT := 1.4  ## Settings > interface size at its largest
const FIELD := 7  ## rivals: the longest results table
const THUMB := 7  ## touch index
const WAIT_S := 60.0  ## simulated s for the results to open
const LEAVE_S := 6.0  ## simulated s from the last tap to the menu

var _old: Dictionary = {}
var _size: Vector2i
var _window: Vector2i
var _by_gesture: bool = false

func _init() -> void:
	timeout_s = 240.0

func before_each() -> void:
	_size = get_window().content_scale_size
	_window = get_window().size
	get_window().size = PHONE  # the headless window is square: pages too tall for a phone fitted in it
	get_window().content_scale_size = PHONE
	for k: String in ["practice_mode", "practice_cup", "howto_seen", "race_weather"]:
		_old[k] = Prefs.get_value("profile", k)
	Prefs.set_value("profile", "howto_seen", 99, false)
	Prefs.set_value("profile", "race_weather", "clear", false)

func after_each() -> void:
	_by_gesture = false
	for k: String in _old:
		Prefs.set_value("profile", k, _old[k], false)
	get_window().content_scale_factor = 1.0
	get_window().content_scale_size = _size
	get_window().size = _window
	Engine.time_scale = 1.0
	get_tree().paused = false

func test_battle() -> void:
	await _finish_and_leave("scrap_brawl", RIOT)

func test_every_other_battle() -> void:
	for f: String in DirAccess.get_files_at("res://data/modes"):
		var id := f.get_basename()
		if f.ends_with(".tres") and id not in ["scrap_brawl", "race", Redline.MODE]:
			await _finish_and_leave(id, RIOT)

## The phone's own Back gesture is a second way home.
func test_back_gesture_leads_home() -> void:
	_by_gesture = true
	await _finish_and_leave("scrap_brawl", RIOT)
	Redline.pending = RedlineCareer.quick_race("neon_bay", 1, FIELD, "easy", "clear", RedlineProfile.player_look(), 5)
	await _finish_and_leave(Redline.MODE, RedlineHub.SCENE)

func test_race_cup() -> void:
	await _finish_and_leave("race", RIOT)

func test_time_trial() -> void:
	await _finish_and_leave("time_trial", RIOT)

func test_daily_challenge() -> void:
	DailyChallenge.pending = DailyChallenge.pick("2026-12-23")
	await _finish_and_leave("race", RIOT)

func test_redline_career() -> void:
	Redline.pending = RedlineCareer.event_race(RedlineCareer.events(0)[0], RedlineProfile.player_look(), 5)
	await _finish_and_leave(Redline.MODE, RedlineHub.SCENE)

func test_redline_quick_race() -> void:
	Redline.pending = RedlineCareer.quick_race("neon_bay", 1, FIELD, "easy", "clear", RedlineProfile.player_look(), 5)
	await _finish_and_leave(Redline.MODE, RedlineHub.SCENE)

func test_redline_arcade() -> void:
	for d: RedlineArcadeDef in RedlineArcade.all():
		Redline.pending = RedlineArcade.race(str(d.id), "neon_bay", FIELD, "easy", "clear", RedlineProfile.player_look(), 5)
		await _finish_and_leave(Redline.MODE, RedlineHub.SCENE, str(d.id))

## The largest interface size leaves the least room.
func test_big_text() -> void:
	get_window().content_scale_factor = BIG_TEXT
	await _finish_and_leave("scrap_brawl", RIOT)
	await _finish_and_leave("race", RIOT)
	Redline.pending = RedlineArcade.race("knockout", "neon_bay", FIELD, "easy", "clear", RedlineProfile.player_look(), 5)
	await _finish_and_leave(Redline.MODE, RedlineHub.SCENE)

func _finish_and_leave(mode: String, home: String, label: String = "") -> void:
	var what := label if not label.is_empty() else mode
	var tree := get_tree()
	await tree.process_frame  # the runner may still be adding this test
	Prefs.set_value("profile", "practice_mode", mode, false)
	Input.emulate_touch_from_mouse = true  # this machine now counts as a touch screen
	var game: Node = (load(MATCH) as PackedScene).instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	Input.emulate_touch_from_mouse = false
	await physics_frames(3)
	assert_eq(Vector2i(get_viewport().get_visible_rect().size), Vector2i(PHONE / get_window().content_scale_factor), "a phone's shape")
	var s: MatchSession = game.get("session")
	assert_true(s.hud.touch != null, "%s: touch controls" % what)
	var n := 0
	while s.mode is RaceMode and not (s.mode as RaceMode).go and n < WAIT_S * 60:
		await physics_frames(10)
		n += 10
	await physics_frames(60)
	if s.mode is RaceMode:  # over the line; the rivals get their grace time
		s.emit_event("race_finish", [s.local_kart_id, 1, (s.mode as RaceMode).race_time])
		s.mode.set("_grace_left", 2.0)
	else:
		s.mode.time_left = 0.5
	n = 0
	while s.hud.results == null and n < WAIT_S * 60:
		await physics_frames(10)
		n += 10
		var go_on := _button(s.hud, ["Continue"])
		if go_on != null and n % 60 == 0:
			_assert_on_screen(go_on, what)
			await _tap(go_on)
	assert_true(s.hud.results != null, "%s: the results open" % what)
	if s.hud.results == null:
		_drop(game)
		return
	await physics_frames(60)
	assert_false(tree.paused, "%s: nothing left paused" % what)
	assert_false(s.hud.touch.is_visible_in_tree(), "%s: the driving buttons are gone" % what)
	var leave := _button(s.hud.results, ["Menu", "Hub"])
	assert_true(leave != null, "%s: a button that leads home" % what)
	if leave != null:
		_assert_on_screen(leave, what)
		if _by_gesture:
			tree.root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		else:
			await _tap(leave)
	n = 0
	while (tree.current_scene == null or tree.current_scene == game) and n < LEAVE_S * 60:
		await physics_frames(5)
		n += 5
	var now := tree.current_scene.scene_file_path if tree.current_scene != null and is_instance_valid(tree.current_scene) else ""
	assert_eq(now, home, "%s: a tap leads home" % what)
	await physics_frames(40)
	assert_near(Transition.cover_alpha(), 0.0, 0.01, "%s: and the dark cover is gone" % what)
	assert_false(Transition.busy)
	assert_near(Engine.time_scale, 1.0, 0.001, "%s: at normal speed" % what)
	_drop(tree.current_scene)
	await physics_frames(3)

func _assert_on_screen(b: Button, what: String) -> void:
	var r := b.get_global_rect()
	var view := Rect2(Vector2.ZERO, b.get_viewport_rect().size)
	assert_true(view.encloses(r), "%s: %s is on the screen (%s in %s)" % [what, b.name, r, view.size])

func _drop(n: Node) -> void:
	if n != null and is_instance_valid(n):
		get_tree().current_scene = null
		n.queue_free()

func _button(from: Node, names: Array) -> Button:
	for id: String in names:
		for b: Button in from.find_children(id, "Button", true, false):
			if b.is_visible_in_tree() and not b.disabled:
				return b
	return null

func _tap(b: Button) -> void:
	var at := get_viewport().get_screen_transform() * b.get_global_rect().get_center()
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = THUMB
		e.position = at
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await physics_frames(4)
