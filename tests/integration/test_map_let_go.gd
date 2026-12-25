extends TestCase
## 2.17: a map that is left is gone, with its pictures. World and yard used to hold each other: every map played stayed in
## video memory until the game was closed.

const MAPS: PackedStringArray = ["sakura", "desert", "harbor", "neon_bay", "costa_alta", "glacier_pass", "crown_city", "neon", "galactic", "underwater",
	"volcano", "jungle", "scrapyard", "winter"]

func _init() -> void:
	timeout_s = 240.0

func after_each() -> void:
	GreyboxArena.force_dressing = false

func test_a_left_map_is_let_go() -> void:
	GreyboxArena.force_dressing = true
	for id: String in MAPS:
		for on_track: bool in [false, true]:
			var a: GreyboxArena = RaceTrack.new() if on_track else load("res://src/arena/greybox_arena.tscn").instantiate()
			if on_track:
				(a as RaceTrack).track_def = load("res://data/tracks/dune_sprint.tres")
			a.theme_id = StringName(id)
			add_child(a)
			await get_tree().process_frame
			var frame: WeakRef = weakref(a.get_meta(&"city")) if a.has_meta(&"city") else null
			assert_true(frame != null and frame.get_ref() != null, "%s has a yard" % id)
			var world: WeakRef = weakref(frame.get_ref().world) if frame != null and frame.get_ref() != null else null
			a.queue_free()
			await get_tree().process_frame
			await get_tree().process_frame
			if frame != null:
				assert_true(frame.get_ref() == null, "%s%s: its yard" % [id, " circuit" if on_track else ""])
			if world != null:
				assert_true(world.get_ref() == null, "%s%s: its world" % [id, " circuit" if on_track else ""])
