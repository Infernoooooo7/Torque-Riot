extends TestCase
## 2.13.1 (owner: "game crashing as soon as i click on riot"): Android keeps why the game died, with the
## crashed thread's stack. The phone report reads it, and RIOT's home opens plain after it died there.

const TMP := "user://test_black_box.cfg"

func before_each() -> void:
	DirAccess.remove_absolute(TMP)

func after_each() -> void:
	DirAccess.remove_absolute(TMP)

# A tombstone as Android writes it (protobuf), made by hand.
func _varint(v: int) -> PackedByteArray:
	var out := PackedByteArray()
	while v > 127:
		out.append((v & 127) | 128)
		v >>= 7
	out.append(v)
	return out

func _num(field: int, v: int) -> PackedByteArray:
	return _varint(field << 3) + _varint(v)

func _bytes(field: int, b: PackedByteArray) -> PackedByteArray:
	return _varint(field << 3 | 2) + _varint(b.size()) + b

func _text(field: int, t: String) -> PackedByteArray:
	return _bytes(field, t.to_utf8_buffer())

func _frame(pc: int, fn: String, lib: String) -> PackedByteArray:
	return _num(1, pc) + (_text(4, fn) if not fn.is_empty() else PackedByteArray()) + _text(6, lib)

func _thread(id: int, name: String, frames: Array) -> PackedByteArray:
	var t := _num(1, id) + _text(2, name)
	for f: PackedByteArray in frames:
		t += _bytes(4, f)
	return _bytes(16, _num(1, id) + _bytes(2, t))

func _tombstone() -> PackedByteArray:
	return _num(1, 1) + _text(2, "maker/phone:16") + _num(5, 4000) + _num(6, 4321) \
		+ _bytes(10, _num(1, 11) + _text(2, "SIGSEGV") + _text(4, "SEGV_MAPERR")) \
		+ _text(14, "abort words") \
		+ _thread(4000, "main", [_frame(1, "nothing", "/system/lib64/libc.so")]) \
		+ _thread(4321, "VkThread", [_frame(0x1f40, "", "/vendor/lib64/hw/vulkan.adreno.so"),
			_frame(0x2abc, "draw_list", "/data/app/~~secret==/base.apk!libgodot_android.so")])

func test_the_crashed_thread_is_read_out_of_androids_file() -> void:
	var t := ExitReason.tombstone(_tombstone())
	assert_eq(t["signal"], "SIGSEGV SEGV_MAPERR")
	assert_eq(t["abort"], "abort words")
	assert_eq(t["thread"], "VkThread", "the thread that crashed, not the first one")
	assert_eq(Array(t["frames"]), ["vulkan.adreno.so+0x1f40", "libgodot_android.so+0x2abc draw_list"],
		"file names only: no paths from the phone")

func test_a_broken_file_never_breaks_the_report() -> void:
	var whole := _tombstone()
	for n in whole.size():
		ExitReason.tombstone(whole.slice(0, n))
	assert_true(ExitReason.tombstone(PackedByteArray([255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255])).has("frames"))

func test_the_reason_in_words() -> void:
	var text := ExitReason.describe(ExitReason.CRASH_NATIVE, "crash", 1766558263000, _tombstone())
	assert_true(text.begins_with("crash in the phone's native code"), text)
	assert_true(text.contains("2025-12-24"), text)
	assert_true(text.contains("SIGSEGV") and text.contains("vulkan.adreno.so+0x1f40"), text)
	assert_true(ExitReason.describe(ExitReason.LOW_MEMORY, "", 0).begins_with("the phone ran out of memory"))
	assert_true(ExitReason.describe(ExitReason.ANR, "Input dispatching timed out", 0).contains("Input dispatching timed out"))

func test_only_deaths_count() -> void:
	assert_true(ExitReason.is_death(ExitReason.CRASH_NATIVE) and ExitReason.is_death(ExitReason.ANR))
	assert_false(ExitReason.is_death(10), "the player closed it")
	assert_false(ExitReason.is_death(16), "an update was installed")
	assert_eq(ExitReason.read().size(), 0, "nothing to read off Android")

func test_the_report_shows_it() -> void:
	var text := PhoneReport.build({"deaths": PackedStringArray(["crash in the phone's native code"])})
	assert_true(text.contains("Android says: crash in the phone's native code"), text)

func _box() -> Node:
	var b: Node = (load("res://src/autoload/black_box.gd") as GDScript).new()
	b.save_path = TMP
	return b

func _die_in(place: String) -> void:
	var a := _box()
	a.open()
	a.at(place)
	a.free()

func test_a_page_the_game_died_on_is_known() -> void:
	for place: String in ["opening main_menu", "main_menu, first pictures", "main_menu"]:
		DirAccess.remove_absolute(TMP)
		_die_in(place)
		for start in 2:  # and it stays known after a clean run
			var b := _box()
			b.open()
			assert_true(b.died_on("main_menu"), "%s, start %d" % [place, start])
			assert_false(b.died_on("hub"))
			b.close()
			b.free()

func test_a_stop_an_older_build_noted_counts_too() -> void:
	var f := ConfigFile.new()
	f.set_value("history", "stop", "2.10.0 in main_menu after a.gd:12 Bad")
	f.save(TMP)
	var b := _box()
	b.open()
	assert_true(b.died_on("main_menu"))
	b.close()
	b.free()

## 2.14.0 and 2.15.0 each tried the full page again and closed again: only a page drawn another way does (RECIPES).
func test_a_newer_build_stays_careful_until_the_page_is_drawn_another_way() -> void:
	var f := ConfigFile.new()
	f.set_value("history", "died", {"main_menu": "0.0.1"})  # an older build closed there
	f.save(TMP)
	var b := _box()
	b.open()
	assert_eq(b.care("main_menu"), b.PLAIN)
	b.cares["main_menu"] = [b.PLAIN, int(b.RECIPES["main_menu"]) - 1]
	assert_false(b.died_on("main_menu"), "the page is another one now")
	b.close()
	b.free()

func test_each_stop_opens_the_page_more_carefully() -> void:
	for want: int in [1, 2, 2]:
		_die_in("main_menu, being built")
		var b := _box()
		b.open()
		assert_eq(b.care("main_menu"), want)
		b.close()
		b.free()

class Info extends RefCounted:
	var reason: int
	func _init(r: int) -> void:
		reason = r
	func getReason() -> int:
		return reason
	func getDescription() -> String:
		return "crash"
	func getTimestamp() -> int:
		return 1766558263000
	func getTraceInputStream() -> Object:
		return null

class Records extends RefCounted:  ## answers like a Java list seen from Godot: "get" is Godot's own
	var all: Array = []
	func size() -> int:
		return all.size()
	func toArray() -> Array:
		return all

func test_androids_records_are_read() -> void:
	var l := Records.new()
	l.all = [Info.new(10), Info.new(ExitReason.CRASH_NATIVE), Info.new(16)]
	var got := ExitReason.of_records(l)
	assert_eq(got.size(), 1)
	assert_true(got[0].begins_with("crash in the phone's native code"), got[0])
	l.all = [Info.new(10), Info.new(1)]
	assert_eq(Array(ExitReason.of_records(l)), ["no crash on record (reasons 10, 1)"], "so a silent report can be told from a broken one")

func test_the_barest_home_still_starts_a_match() -> void:
	var was: Dictionary = BlackBox.cares
	BlackBox.cares = {"main_menu": [BlackBox.BARE, BlackBox.RECIPES["main_menu"]]}
	var m: Control = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await physics_frames(3)
	assert_true(m.find_child("MenuBackdrop", true, false) == null, "no backdrop")
	for id: String in ["battle", "race", "trial", "daily", "wifi"]:
		m.choose(id, false)
		await physics_frames(2)
		assert_true((m.tiles[id] as PictureTile).picture == null)
	m.choose("battle", false)
	assert_true(m.panel.find_child("Start", true, false) is Button)
	assert_true(m.message.visible and m.message.text.contains("phone report"), "it says what happened")
	m.free()
	BlackBox.cares = was

func test_riots_home_is_plain_after_it_died_there() -> void:
	var live := MenuBackdrop.for_home(false)
	assert_true(live is MenuBackdrop)
	live.free()
	var still := MenuBackdrop.for_home(true)
	assert_true(still is TextureRect and (still as TextureRect).texture != null, "a picture, nothing in 3D")
	assert_eq(still.find_children("*", "SubViewport", true, false).size(), 0)
	still.free()

func test_after_a_crash_there_the_home_is_a_still_picture() -> void:
	var plain := MenuBackdrop.for_home(true)
	var live := MenuBackdrop.for_home(false)
	assert_true(plain is TextureRect and (plain as TextureRect).texture != null, "a picture")
	assert_eq(plain.find_children("*", "SubViewport", true, false).size(), 0, "and nothing in 3D")
	assert_true(live is MenuBackdrop, "otherwise the car on its stage")
	plain.free()
	live.free()
