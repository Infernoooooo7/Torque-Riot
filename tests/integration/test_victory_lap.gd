extends TestCase
## 1.0.22: the victory lap. Once you cross the line for the last time your car drives itself (the host
## steers it, it never fires), and your screen cuts between TV cameras placed around the circuit,
## zoomed in on your car, until the results come up.

func _init() -> void:
	timeout_s = 300.0

func _race() -> Array:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.path.pos_at(10.0), t.path.heading_at(10.0))
	CombatHarness.script_local_input(s)
	s.create_presentation(false)
	var cam := KartCamera.new()
	s.add_child(cam)
	cam.follow(s.karts[me] as Kart)
	s.juice.camera = cam
	var race := s.mode as RaceMode
	while not race.go:
		await physics_frames(1)
	return [s, t, me, cam, race]

func test_the_car_drives_itself_after_the_finish() -> void:
	var r: Array = await _race()
	var s: MatchSession = r[0]
	var me: int = r[2]
	var k := s.karts[me] as Kart
	s.host_set_frame(me, InputFrame.make(0.0))  # hands off
	await physics_frames(30)
	assert_lt(k.get_speed(), 1.0, "your car waits for you before the finish")
	s.emit_event("race_finish", [me, 1, 60.0])
	var fired := false
	for f in 150:
		await physics_frames(1)
		fired = fired or k.get_input().fire
	assert_gt(k.get_speed(), 5.0, "the autopilot drives on (%.1f m/s)" % k.get_speed())
	assert_false(fired, "and never fires at the cars still racing")
	s.queue_free()

func test_tv_cameras_film_your_car() -> void:
	var r: Array = await _race()
	var s: MatchSession = r[0]
	var t: RaceTrack = r[1]
	var me: int = r[2]
	var cam: KartCamera = r[3]
	var k := s.karts[me] as Kart
	var points := t.tv_camera_points()
	assert_gt(float(points.size()), 4.0, "TV cameras around the circuit")
	s.emit_event("race_finish", [me, 1, 60.0])
	await physics_frames(5)
	assert_eq(cam.view, "tv", "the screen goes to the TV cameras")
	var seen := {}
	for f in 360:
		await physics_frames(1)
		var at := cam.lens().global_position
		var nearest := 0
		for i in points.size():
			if points[i].distance_to(at) < points[nearest].distance_to(at):
				nearest = i
		assert_lt(points[nearest].distance_to(at), 0.5, "the lens sits on a TV camera")
		seen[nearest] = true
		var to_car := (k.get_kart_position() - at).normalized()
		assert_gt(-cam.lens().global_basis.z.dot(to_car), 0.9, "looking at your car")
		if f % 60 != 0:
			continue
	assert_gt(float(seen.size()), 1.0, "it cuts to the next camera as the car drives on")
	s.queue_free()

func test_racing_on_is_untouched_before_your_finish() -> void:
	var r: Array = await _race()
	var s: MatchSession = r[0]
	var me: int = r[2]
	var cam: KartCamera = r[3]
	var rival := CombatHarness.kart(s, (r[1] as RaceTrack).path.pos_at(20.0), (r[1] as RaceTrack).path.heading_at(20.0), "Rival")
	s.emit_event("race_finish", [rival, 1, 60.0])  # someone else wins
	await physics_frames(30)
	assert_ne(cam.view, "tv", "your camera stays yours")
	assert_false((s.mode as RaceMode).autopilot(me), "and your car stays yours")
	s.queue_free()
