extends TestCase
## 2.2.3 (owner: "a lot of bugs and crashes"): the game remembers how its matches ran, which errors it met and
## where it was when it stopped without being closed, and the phone report says so.

const TMP := "user://test_black_box.cfg"

func before_each() -> void:
	DirAccess.remove_absolute(TMP)

func after_each() -> void:
	DirAccess.remove_absolute(TMP)

func test_a_run_is_summed_up_by_its_slow_frames_too() -> void:
	var r := RunStats.new()
	for i in 990:
		r.add(1.0 / 60.0)
	for i in 10:
		r.add(0.1)
	assert_near(r.average_fps(), 1000.0 / (990.0 / 60.0 + 1.0), 0.1)
	assert_near(r.low_fps(), 10.0, 0.6, "the slowest hundredth of the frames")
	assert_near(r.worst_ms(), 100.0, 0.1)
	assert_eq(r.stutters, 10, "frames that took more than %d ms" % int(RunStats.STUTTER_MS))
	assert_near(r.seconds, 17.5, 0.01)

func test_an_empty_run_says_nothing() -> void:
	var r := RunStats.new()
	assert_eq(r.average_fps(), 0.0)
	assert_eq(r.low_fps(), 0.0)

func _box() -> Node:
	var b: Node = (load("res://src/autoload/black_box.gd") as GDScript).new()
	b.save_path = TMP
	return b

func test_a_game_that_stopped_by_itself_is_remembered_once() -> void:
	var a := _box()
	a.open()
	assert_eq(a.last_stop, "", "a first start")
	a.at("Free Ride, red_mesa")
	a.free()  # gone without a goodbye
	var b := _box()
	b.open()
	assert_true(b.last_stop.contains("Free Ride, red_mesa"), b.last_stop)
	b.close()
	b.free()
	var c := _box()
	c.open()
	assert_true(c.last_stop.contains("red_mesa"), "still in the report after a clean run")
	c.close()
	c.free()

func test_leaving_the_app_is_not_a_crash() -> void:
	var a := _box()
	a.open()
	a.at("Race, harbor")
	a.notification(Node.NOTIFICATION_APPLICATION_PAUSED)  # Android ends games in the background as it likes
	a.free()
	var b := _box()
	b.open()
	assert_eq(b.last_stop, "")
	b.at("Race, harbor")
	b.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	b.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	b.free()
	var c := _box()
	c.open()
	assert_true(c.last_stop.contains("harbor"), "but one that stops after coming back is")
	c.close()
	c.free()

func test_errors_are_counted_and_kept_short() -> void:
	var e := ErrorTrail.new()
	for i in 5:
		e.note("res://src/a.gd", 12, "Invalid access to 'x'")
	for i in 20:
		e.note("res://src/b%d.gd" % i, i, "Other")
	var lines := e.lines()
	assert_true(lines.size() <= ErrorTrail.KEEP, "kept short: %d" % lines.size())
	assert_true(lines[0].contains("a.gd:12") and lines[0].contains("x5"), "the first error is the telling one: " + lines[0])

func test_the_report_tells_about_matches_stops_and_errors() -> void:
	var text := PhoneReport.build({"matches": PackedStringArray(["Race, harbor: 58 FPS", "Free Ride: 61 FPS"]), "last_stop": "2.2.3 in Free Ride", "errors": PackedStringArray(["a.gd:12 x5 Bad"])})
	assert_true(text.contains("Match: Race, harbor: 58 FPS"), text)
	assert_true(text.contains("Match: Free Ride: 61 FPS"), text)
	assert_true(text.contains("Stopped by itself: 2.2.3 in Free Ride"), text)
	assert_true(text.contains("Error: a.gd:12 x5 Bad"), text)
	assert_true(PhoneReport.build({}).contains("Stopped by itself: no"), "and says when there is nothing")

## 2.14.0: what the engine keeps from match to match shows only here.
func test_a_match_says_how_much_memory_is_in_use() -> void:
	var b := _box()
	b._place = "Race, harbor"
	b._stats = RunStats.new()
	b._stats.add(1.0 / 60.0)
	var line: String = b.summary()
	var memory := RegEx.create_from_string("memory ([0-9]+) MB, ([0-9]+) pipelines").search(line)
	assert_true(memory != null, line)
	assert_gt(memory.get_string(1).to_int(), 50, line)
	b.free()
