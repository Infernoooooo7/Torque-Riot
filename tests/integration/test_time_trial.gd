extends TestCase
## 0.13.0: Time Trial — a race alone (no bots, crates or pistol) on a circuit you pick, against a ghost
## of your best lap there (recorded on this device, replayed as a see-through car).

const TRACK := "dune_sprint"

func _init() -> void:
	timeout_s = 600.0

func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GhostLap.path_for(TRACK)))

func after_each() -> void:
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")
	Prefs.set_value("profile", "best_laps", {})

func test_ghost_save_load_and_sampling() -> void:
	var samples := [[0.0, 0.0, 0.0, 0.0], [1.0, 10.0, 0.0, 0.5], [2.0, 10.0, 10.0, 1.0]]
	GhostLap.save_ghost(TRACK, 42.0, samples)
	var g := GhostLap.load_ghost(TRACK)
	assert_near(float(g["time"]), 42.0, 0.001)
	assert_eq((g["samples"] as Array).size(), 3)
	var mid := GhostLap.sample_at(g["samples"], 0.5)
	assert_lt((mid[0] as Vector3).distance_to(Vector3(5, 0, 0)), 0.01, "interpolated position")
	assert_near(float(mid[1]), 0.25, 0.001, "interpolated heading")
	assert_true(GhostLap.load_ghost("no_such_track").is_empty())

func test_time_trial_is_a_race_alone() -> void:
	Prefs.set_value("profile", "practice_mode", "time_trial")
	Prefs.set_value("profile", "practice_track", TRACK)
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(3)
	var s: MatchSession = d.get("session")
	assert_true(s.mode is RaceMode)
	assert_eq(str((s.arena as RaceTrack).track_def.id), TRACK, "the picked circuit")
	assert_eq(s.karts.size(), 1, "no bots")
	assert_true(s.combat.enabled_weapons.is_empty(), "no crate weapons")
	assert_false(s.combat.mode.sidearm, "no pistol")
	assert_true(s.find_child("GhostLap", true, false) != null, "ghost car ready")
	d.queue_free()

func test_a_lap_becomes_the_ghost_for_the_next() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "time_trial": true, "track": TRACK, "race_laps": 3})
	var t := s.arena as RaceTrack
	s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	var driver := BotDriver.new(t.get_waypoints(), 0)
	driver.combat = s.combat
	driver.kart_id = s.local_kart_id
	s.input_source = func(tick: int) -> InputFrame: return driver.think(s.karts[s.local_kart_id], tick)
	s.create_presentation(false)
	var ghost := s.find_child("GhostLap", true, false) as GhostLap
	var laps := CombatHarness.count_events(s, "race_lap")
	var n := 0
	while laps.is_empty() and n < 60 * 90:
		await physics_frames(30)
		n += 30
	assert_eq(laps.size(), 1, "first lap done")
	var saved := GhostLap.load_ghost(TRACK)
	assert_false(saved.is_empty(), "best lap saved as the ghost")
	assert_near(float(saved["time"]), float(laps[0][2]), 0.05)
	await physics_frames(120)
	assert_true(ghost.car.visible, "the ghost races alongside on lap 2")
	var p0 := ghost.car.global_position
	await physics_frames(60)
	assert_gt(ghost.car.global_position.distance_to(p0), 5.0, "and it moves")
	s.queue_free()
