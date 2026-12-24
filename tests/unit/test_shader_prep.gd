extends TestCase
## 2.14.0: in Godot 4.7.2 a shader that is first needed while pipelines wait can lock the game up for good
## (godotengine/godot#123060). So every shader is compiled once after an update, in an order that can't.

const HARVEST := preload("res://tools/gfx/material_harvest.gd")
const STAMP := "user://test_graphics_ready.cfg"

## Writes down what is asked of the engine instead of asking it.
class Diary extends ShaderPrep:
	var lines: PackedStringArray = []

	func _start(look: Dictionary) -> Material:
		lines.append("start")
		return super._start(look)

	func _taken() -> void:
		lines.append("taken")
		super._taken()

	func _use(m: Material, i: int) -> Variant:
		lines.append("use")
		return super._use(m, i)

## Compiles nothing and stays: for looking at the page.
class Still extends ShaderPrep:
	func run() -> void:
		moved.emit(0.5)

func before_each() -> void:
	ShaderPrep.stamp_path = STAMP
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STAMP))

func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STAMP))
	ShaderPrep.stamp_path = ShaderPrep.STAMP
	BlackBox.died.erase(ShaderPrep.PLACE)

func _deck() -> ShaderDeck:
	return load(ShaderPrep.DECK) as ShaderDeck

func test_every_shader_file_is_in_the_deck() -> void:
	var listed := {}
	for look in _deck().looks:
		listed[look.get(ShaderLook.FILE, "")] = true
	var files := HARVEST.shader_files("res://src")
	assert_true(files.size() > 60, "%d shader files found" % files.size())
	for f in files:
		assert_true(listed.has(f), "%s is not in the deck: run scripts/build_shader_deck.sh" % f)
	for f: String in listed:
		assert_true(f.is_empty() or ResourceLoader.exists(f), "%s is gone: run scripts/build_shader_deck.sh" % f)

func test_a_look_is_the_switches_not_the_values() -> void:
	var a := StandardMaterial3D.new()
	a.albedo_color = Color.RED
	a.roughness = 0.3
	var b := StandardMaterial3D.new()
	b.albedo_texture = GradientTexture1D.new()
	b.render_priority = 3
	assert_eq(ShaderLook.key(ShaderLook.of(a)), ShaderLook.key(ShaderLook.of(b)), "colours and pictures share a shader")
	b.cull_mode = BaseMaterial3D.CULL_DISABLED
	b.emission_enabled = true
	assert_true(ShaderLook.key(ShaderLook.of(a)) != ShaderLook.key(ShaderLook.of(b)), "a switch makes another shader")
	var again := ShaderLook.make(ShaderLook.of(b))
	assert_eq(ShaderLook.key(ShaderLook.of(again)), ShaderLook.key(ShaderLook.of(b)), "made again from its name")

## Taken by the workers before the main thread waits for it: then the wait always ends.
func test_shaders_are_taken_by_the_workers_before_they_are_used() -> void:
	var d := Diary.new()
	add_child(d)
	await d.run()
	var waiting := 0
	var starts := 0
	for line in d.lines:
		match line:
			"start":
				waiting += 1
				starts += 1
			"taken":
				waiting = 0
			"use":
				assert_eq(waiting, 0, "a shader is used while others are still in the queue")
	assert_eq(starts, _deck().looks.size(), "every shader is started")
	d.queue_free()

func test_runs_once_after_each_update() -> void:
	assert_true(ShaderPrep.missing(), "first start")
	assert_eq(ShaderPrep.report(), "", "nothing to report yet")
	var p := ShaderPrep.new()
	add_child(p)
	var shares: Array[float] = []
	p.moved.connect(func(share: float) -> void: shares.append(share))
	await p.run()
	assert_true(shares.size() > 3 and is_equal_approx(shares[-1], 1.0), "the bar ends full: %s" % [shares])
	for i in range(1, shares.size()):
		assert_true(shares[i] > shares[i - 1], "the bar only moves on")
	assert_true(not ShaderPrep.missing(), "ready from now on")
	assert_true(ShaderPrep.report().contains(": %d in " % _deck().looks.size()), "the phone report says how long it took: " + ShaderPrep.report())
	var c := ConfigFile.new()
	c.load(STAMP)
	c.set_value("ready", "version", "0.0.1")
	c.save(STAMP)
	assert_true(ShaderPrep.missing(), "again after an update")
	p.queue_free()

## The engine never deletes the shaders of older builds: 13 MB more with every update.
func test_shaders_of_older_builds_dont_pile_up() -> void:
	var store := "user://test_shader_store"
	DirAccess.make_dir_recursive_absolute(store + "/a/b")
	for i in 3:
		var f := FileAccess.open("%s/a/b/%d.cache" % [store, i], FileAccess.WRITE)
		f.store_buffer(PackedByteArray([1, 2, 3, 4]))
		f.close()
	ShaderPrep.clear_old(store, 100)
	assert_eq(DirAccess.get_files_at(store + "/a/b").size(), 3, "kept while they are few")
	ShaderPrep.clear_old(store, 10)
	assert_eq(DirAccess.get_files_at(store + "/a/b").size(), 0, "gone when they pile up")
	for d: String in ["/a/b", "/a", ""]:
		DirAccess.remove_absolute(store + d)

## A phone that dies of one of these shaders must still get into the game the next time.
func test_is_left_out_after_it_ended_the_game() -> void:
	assert_eq(BlackBox.page_of("%s, road" % ShaderPrep.PLACE), ShaderPrep.PLACE, "the phone report names the shader")
	BlackBox.died[ShaderPrep.PLACE] = str(ProjectSettings.get_setting("application/config/version"))
	assert_true(not ShaderPrep.due(), "skipped")

func test_the_page_shows_its_words_and_the_bar() -> void:
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1426, 648)]:
		var vp := SubViewport.new()
		vp.size = size
		add_child(vp)
		var page := (load("res://src/ui/prep_page.tscn") as PackedScene).instantiate()
		(page.get("prep") as ShaderPrep).free()
		page.set("prep", Still.new())
		vp.add_child(page)
		await get_tree().process_frame
		await get_tree().process_frame
		var below := 0.0
		for n: String in ["Logo", "What", "Why", "Progress"]:
			var c := page.find_child(n, true, false) as Control
			var r := c.get_global_rect()
			assert_true(Rect2(Vector2.ZERO, size).encloses(r) and r.size.y > 0.0, "%s %s on the screen: %s" % [size, n, r])
			assert_true(r.position.y >= below, "%s %s under the one before: %s" % [size, n, r])
			below = r.end.y
		var bar := page.find_child("Progress", true, false) as ProgressBar
		assert_true(bar.size.x > size.x * 0.8, "%s the bar is as wide as the page: %s" % [size, bar.size])
		assert_eq(bar.value, 0.5, "the bar follows the work")
		assert_true(not page.call("can_go_back"), "nothing to go back to")
		vp.queue_free()
		await get_tree().process_frame

func test_pages_draw_with_nothing_outside_the_deck() -> void:
	var listed := {}
	for look in _deck().looks:
		listed[ShaderLook.key(look)] = true
	for page: String in ["res://src/ui/main_menu.tscn", "res://src/ui/garage.tscn", "res://src/redline/ui/hub.tscn"]:
		var h := HARVEST.new()
		var n := (load(page) as PackedScene).instantiate()
		add_child(n)
		await physics_frames(3)
		h.take(n)
		n.queue_free()
		await physics_frames(2)
		assert_true(h.looks.size() > 0, "%s has materials" % page)
		for k: String in h.looks:
			assert_true(listed.has(k), "%s draws with %s, which is not in the deck: run scripts/build_shader_deck.sh" % [page.get_file(), k])
