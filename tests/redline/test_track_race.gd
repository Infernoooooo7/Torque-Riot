extends TestCase
## REDLINE tracks under a real race: bots drive full-size cars by input only; laps and gates count,
## nobody falls through, and a car that leaves the world is set back on the road.

func _session(track: String, bots: int = 2) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": track, "bots": bots, "seed": 5, "race_laps": 1, "weather": "clear"}, {1: {"name": "T"}})
	return s

func test_a_lap_can_be_driven_and_counted() -> void:
	var s := _session("neon_bay")
	var laps: Array = []
	var under := 0
	var t := s.arena as RedlineTrack
	var mode := s.mode as RaceMode
	for tick in 60 * 150:
		await physics_frames(1)
		if tick % 10 == 0:
			for id: int in s.karts:
				var p := (s.karts[id] as Kart).get_kart_position()
				if p.y < t.path.positions[t.path.closest(p)].y - 1.0:
					under += 1
		if int(mode.state(1).get("laps", 0)) >= 1:
			laps.append(mode.state(1)["best_lap"])
			break
	assert_eq(under, 0, "nobody sinks through the road")
	assert_eq(laps.size(), 1, "a rival's lap counts once every gate is passed (at %s)" % [mode.state(1)])
	print("LAP ", laps)
	s.queue_free()

func test_a_car_out_of_the_world_comes_back() -> void:
	for d in Redline.tracks():
		if d.points3.is_empty():
			continue
		var s := _session(str(d.id), 0)
		await physics_frames(3)
		var t := s.arena as RedlineTrack
		var car := s.karts[0] as Kart
		var i := t.path.count() / 3
		car.respawn_at(t.path.positions[i] + t.path.right_at(i) * (t.wall_line(i) + 9.0) + Vector3.UP * 2.0, 0.0)
		await physics_frames(20)
		var k := t.path.closest(car.get_kart_position())
		assert_lt(absf(t.path.lateral(car.get_kart_position(), k)), t.wall_line(k), "%s: back on the road" % d.id)
		assert_lt(absf(car.get_kart_position().y - t.path.positions[k].y), 2.0, "%s: at road height" % d.id)
		s.queue_free()
