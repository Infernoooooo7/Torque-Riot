extends TestCase
## REDLINE tracks under a real race: bots drive full-size cars by input only; laps and gates count,
## nobody falls through, and a car that leaves the world is set back on the road.

func _session(track: String, bots: int = 2) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": track, "bots": bots, "seed": 5, "race_laps": 1, "weather": "clear"}, {1: {"name": "T"}})
	return s

func test_a_lap_can_be_driven_and_counted() -> void:
	timeout_s = 120.0  # six whole laps; how fast this machine is says nothing about them
	for d in Redline.tracks():
		if not d.points3.is_empty():
			await _drive_a_lap(str(d.id))

func _drive_a_lap(id: String) -> void:
	var s := _session(id)
	var laps: Array = []
	var under := 0
	var t := s.arena as RedlineTrack
	var mode := s.mode as RaceMode
	for tick in 60 * 150:
		await physics_frames(1)
		if tick % 10 == 0:
			for k: int in s.karts:
				var p := (s.karts[k] as Kart).get_kart_position()
				var i := t.path.closest(p)
				if p.y < t.path.surface_point(t.path.dists[i], t.path.lateral(p, i)).y - 0.5:
					under += 1  # against the road where the car is: a bank's inside lies metres below its centre
		if int(mode.state(1).get("laps", 0)) >= 1:
			laps.append(mode.state(1)["best_lap"])
			break
	assert_eq(under, 0, "%s: nobody sinks through the road" % id)
	assert_eq(laps.size(), 1, "%s: a rival's lap counts once every gate is passed (at %s)" % [id, mode.state(1)])
	print("LAP %s %s" % [id, laps])
	s.queue_free()

func test_out_of_bounds_is_noticed() -> void:
	for d in Redline.tracks():
		if d.points3.is_empty():
			continue
		var t := RedlineTrack.new()
		t.track_def = d
		add_child(t)
		for i in range(0, t.path.count(), 50):
			var p := t.path.positions[i]
			for x: float in [-0.95, 0.0, 0.95]:
				assert_false(t.is_out(t.path.surface_point(t.path.dists[i], t.wall_line(i) * x) + Vector3.UP * 0.5, i), "%s: on the road is in" % d.id)
			assert_false(t.is_out(p + Vector3.UP * 5.0, i), "%s: a jump is not out" % d.id)
			assert_true(t.is_out(p + Vector3.DOWN * 6.0, i), "%s: under the road is out" % d.id)
			assert_true(t.is_out(p + t.path.right_at(i) * (t.wall_line(i) + 6.0), i), "%s: behind the barrier is out" % d.id)
		t.queue_free()
