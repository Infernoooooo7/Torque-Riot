extends TestCase
## 2.2 (owner: "Add some animation when we start matchmaking and for everything else", "Add more insane
## start up animation"): the start-up show, the search for drivers, and pages and buttons that move.

const MATCH := "res://src/main/drive_test.tscn"

var _mode: Variant
var _left: Node

func _init() -> void:
	timeout_s = 120.0

func before_each() -> void:
	_mode = Prefs.get_value("profile", "practice_mode")
	Prefs.set_value("profile", "howto_seen", 99, false)

func after_each() -> void:
	Prefs.set_value("profile", "practice_mode", _mode, false)
	Prefs.set_value("access", "reduced_motion", false, false)
	StartShow.due = false
	get_tree().paused = false
	if is_instance_valid(_left):
		if get_tree().current_scene == _left:
			get_tree().current_scene = null
		_left.queue_free()
	_left = null
	await get_tree().process_frame

func _wait(done: Callable, most_s: float) -> bool:
	var until := Time.get_ticks_msec() + int(most_s * 1000.0)
	while not done.call() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	return done.call()

func _launch() -> Screen:
	StartShow.due = true
	var s: Screen = (load("res://src/ui/launch.tscn") as PackedScene).instantiate()
	_left = s
	add_child(s)
	return s

func _halves(s: Screen) -> Array:
	return ["Riot", "Redline"].map(func(n: String) -> Node: return s.find_child(n, true, false))

func test_the_show_plays_once_and_gives_way() -> void:
	var s := _launch()
	assert_false(StartShow.due, "once per start")
	assert_true(s.has_node("StartShow"))
	for h: Control in _halves(s):
		assert_gt(absf(h.position.x), 100.0, "the games wait off the screen")
	assert_true(await _wait(func() -> bool: return not s.has_node("StartShow"), 30.0), "it ends by itself")
	await get_tree().create_timer(0.7).timeout
	for h: Control in _halves(s):
		assert_near(h.position.x, 0.0, 0.5, "in place")
	assert_near(s.header.modulate.a, 1.0, 0.01)

func test_a_tap_skips_the_show() -> void:
	var s := _launch()
	var show: StartShow = s.get_node("StartShow")
	for i in 8:
		await get_tree().process_frame
	assert_lt(show.time, UiMotion.rules().launch_at)
	var tap := InputEventMouseButton.new()  # a touch arrives as one
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = get_viewport().get_screen_transform() * Vector2(200, 200)
	get_viewport().push_input(tap)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_gt(show.time, UiMotion.rules().part_at - 0.01, "straight to the end")
	assert_eq(show.mouse_filter, Control.MOUSE_FILTER_IGNORE, "and the games can be tapped")

func test_reduced_motion_only_shows_the_name() -> void:
	Prefs.set_value("access", "reduced_motion", true, false)
	var s := _launch()
	assert_true((s.get_node("StartShow") as StartShow).hall == null, "no camera flight")
	assert_true(await _wait(func() -> bool: return not s.has_node("StartShow"), UiMotion.rules().show_s_reduced + 1.5))

## From the menu into a match: every driver gets a card, then the match runs with nothing left over it.
func test_finding_drivers() -> void:
	for mode: String in ["scrap_brawl", Redline.MODE]:
		var tree := get_tree()
		await tree.process_frame
		Prefs.set_value("profile", "practice_mode", mode, false)
		if mode == Redline.MODE:
			Redline.pending = RedlineCareer.quick_race("neon_bay", 1, 5, "easy", "clear", RedlineProfile.player_look(), 5)
		var from := Node.new()
		tree.root.add_child(from)
		tree.current_scene = from
		Transition.go(MATCH)
		assert_true(await _wait(func() -> bool: return Transition.finding != null, 3.0), "%s: the search opens" % mode)
		var found: Matchmaking = Transition.finding
		assert_true(await _wait(func() -> bool: return found.cards.size() > 0, 40.0), "%s: drivers found" % mode)
		_left = tree.current_scene
		var session: MatchSession = _left.get("session")
		assert_eq(found.cards.size(), session.karts.size(), "%s: a card for everybody" % mode)
		assert_eq(found.cards.filter(func(c: Dictionary) -> bool: return c["you"]).size(), 1, "one of them is you")
		for c: Dictionary in found.cards:
			assert_false(str(c["name"]).is_empty())
			assert_false(str(c["car"]).is_empty())
		assert_true(tree.paused, "%s: nobody drives off meanwhile" % mode)
		assert_true(await _wait(func() -> bool: return Transition.finding == null, 12.0), "%s: it opens up" % mode)
		assert_false(tree.paused)
		assert_false(Transition.busy)
		assert_near(Transition.cover_alpha(), 0.0, 0.01)
		tree.current_scene = null
		_left.queue_free()
		await tree.process_frame

## 2.15: a new player's first battle ran on behind the "How to play" card; they could be smashed while reading it.
func test_the_first_battle_waits_for_lets_go() -> void:
	var tree := get_tree()
	Prefs.set_value("profile", "howto_seen", 0, false)
	Prefs.set_value("profile", "practice_mode", "scrap_brawl", false)
	var from := Node.new()
	tree.root.add_child(from)
	tree.current_scene = from
	Transition.go(MATCH)
	assert_true(await _wait(func() -> bool: return Transition.finding != null, 3.0))
	assert_true(await _wait(func() -> bool: return Transition.finding == null, 50.0), "the show is over")
	_left = tree.current_scene
	var hud: Hud = (_left.get("session") as MatchSession).hud
	assert_true(is_instance_valid(hud.how_to), "the card is up")
	assert_true(tree.paused, "and the battle waits for it")
	(hud.how_to.find_child("Go", true, false) as Button).pressed.emit()
	await tree.process_frame
	assert_false(tree.paused, "until Let's go")

func test_a_match_starts_plainly_with_reduced_motion() -> void:
	Prefs.set_value("access", "reduced_motion", true, false)
	await get_tree().process_frame
	Prefs.set_value("profile", "practice_mode", "scrap_brawl", false)
	var from := Node.new()
	get_tree().root.add_child(from)
	get_tree().current_scene = from
	Transition.go(MATCH)
	assert_true(await _wait(func() -> bool: return not Transition.busy, 40.0))
	assert_true(Transition.finding == null)
	_left = get_tree().current_scene
	assert_false(get_tree().paused)

func test_pieces_arrive_and_settle() -> void:
	var box := VBoxContainer.new()
	add_child(box)
	var buttons: Array[Button] = []
	for i in 4:
		buttons.append(UiKit.button(box, "B%d" % i, func() -> void: pass))
	UiMotion.arrive(box)
	assert_near(buttons[3].modulate.a, 0.0, 0.01, "the last one still to come")
	await get_tree().create_timer(0.8).timeout
	for b in buttons:
		assert_near(b.scale.x, 1.0, 0.001)
		assert_near(b.modulate.a, 1.0, 0.001)
	buttons[0].button_down.emit()
	await get_tree().create_timer(0.12).timeout
	assert_lt(buttons[0].scale.x, 0.99, "gives under the thumb")
	buttons[0].button_up.emit()
	await get_tree().create_timer(0.4).timeout
	assert_near(buttons[0].scale.x, 1.0, 0.001)
	box.queue_free()
