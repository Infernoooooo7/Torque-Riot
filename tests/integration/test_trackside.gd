extends TestCase
## 0.12.4 trackside realism: a grandstand with a crowd on the start straight, tyre walls on the outside
## of tight bends, 3-2-1 braking boards before them — all clear of the road, few draws — and wheels
## kicking up dust / snow on dusty or snowy venues and spray in the rain.

func _init() -> void:
	timeout_s = 300.0

func _track(theme: String, track: String = "riot_ring") -> RaceTrack:
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/%s.tres" % track)
	t.theme_id = theme
	add_child(t)
	return t

## Distance from p to the nearest centreline point.
func _road_gap(t: RaceTrack, p: Vector3) -> float:
	return t.path.positions[t.path.closest(p)].distance_to(Vector3(p.x, 0, p.z))

func test_grandstand_tyre_walls_and_boards_clear_of_the_road() -> void:
	for f: String in DirAccess.get_files_at("res://data/tracks"):  # every circuit
		if not f.ends_with(".tres"):
			continue
		var track := f.get_basename()
		var t := _track("harbor", track)
		await physics_frames(1)
		var stand := t.find_child("Grandstand", false, false) as Node3D
		assert_true(stand != null, track + ": grandstand")
		var crowd := t.find_child("Crowd", true, false) as MultiMeshInstance3D
		assert_true(crowd != null and crowd.multimesh.instance_count >= 60, track + ": a crowd in the stand")
		var tyres := t.find_child("TyreWalls", false, false) as MultiMeshInstance3D
		assert_true(tyres != null and tyres.multimesh.instance_count >= 30, track + ": tyre walls in the bends")
		var boards := t.find_children("BrakeBoards*", "MultiMeshInstance3D", false, false)
		assert_eq(boards.size(), 3, track + ": 3, 2 and 1 boards")
		var clear := t.track_def.road_width * 0.5 + t.track_def.runoff
		for xf: Transform3D in (tyres.get_meta("xforms") as Array):
			assert_gt(_road_gap(t, xf.origin), clear, "%s: tyres off the road" % track)
		for c: Vector3 in stand.get_meta("footprint"):
			assert_gt(_road_gap(t, c), clear + 1.0, "%s: stand clear of the road" % track)
		for b: MultiMeshInstance3D in boards:
			for xf: Transform3D in (b.get_meta("xforms") as Array):
				assert_gt(_road_gap(t, xf.origin), clear, "%s: boards off the road" % track)
		t.queue_free()
		await physics_frames(1)

func test_trackside_costs_few_draws() -> void:
	var t := _track("desert")
	await physics_frames(1)
	var nodes := 0
	for n: String in ["Grandstand", "TyreWalls", "BrakeBoards3", "BrakeBoards2", "BrakeBoards1"]:
		var node := t.find_child(n, false, false)
		assert_true(node != null, n)
		nodes += node.find_children("*", "GeometryInstance3D", true, false).size() + (1 if node is GeometryInstance3D else 0)
	assert_lt(nodes, 10, "trackside dressing: %d mesh nodes" % nodes)
	t.queue_free()

func test_wheels_kick_up_dust_snow_and_spray() -> void:
	assert_eq(GreyboxArena.load_theme("desert").kick_up, "dust")
	assert_eq(GreyboxArena.load_theme("winter").kick_up, "snow")
	var s := CombatHarness.session(self, {"mode": "race", "map": "desert", "race_laps": 3})
	var t := s.arena as RaceTrack
	var k := CombatHarness.kart(s, t.path.pos_at(5.0), t.path.heading_at(5.0), "K")
	s.create_presentation(false)
	while not (s.mode as RaceMode).go:
		await physics_frames(1)
	var kart := s.karts[k] as Kart
	await physics_frames(5)
	var kick := kart.get_node_or_null("KickUp") as CPUParticles3D
	assert_true(kick == null or not kick.emitting, "standing still: no dust")
	await CombatHarness.frames(self, s, k, InputFrame.make(1.0), 90)
	kick = kart.get_node_or_null("KickUp") as CPUParticles3D
	assert_true(kick != null and kick.emitting, "at speed on the desert: dust")
	assert_eq(s.juice.kick_kind(k), "dust")
	s.arena.set_rain(true, 1.0)
	await physics_frames(3)
	assert_eq(s.juice.kick_kind(k), "spray", "rain: spray instead")
	s.queue_free()

## Floor decorations meant for the open yard (winter ice sheets, volcano lava veins) stay off the road.
func test_yard_floor_decor_stays_off_the_road() -> void:
	GreyboxArena.force_dressing = true
	for spec: Array in [["winter", "IcePatches", 6.0], ["volcano", "LavaVeins", 3.0]]:
		var t := _track(spec[0])
		await physics_frames(1)
		var mmi := t.find_child(spec[1], true, false) as MultiMeshInstance3D
		assert_true(mmi != null, spec[1])
		for xf: Transform3D in (mmi.get_meta("xforms") as Array):
			assert_gt(_road_gap(t, xf.origin), t.track_def.road_width * 0.5 + float(spec[2]) - 0.01,
				"%s: decoration off the road" % spec[1])
		assert_true(t.keeps_clear(t.path.pos_at(100.0), 1.0), "the road is kept clear")
		t.queue_free()
		await physics_frames(1)
	GreyboxArena.force_dressing = false
