extends TestCase
## 2.2: walls cost speed, and ramps are for stunts: a barrel roll (steer in the air) or a flat spin (hold
## drift in the air) that always comes round before the landing, and pays nitro.

const RAMP_FROM := 200.0
const TRACKS: Array[String] = ["neon_bay", "costa_alta", "glacier_pass", "red_mesa", "sakura_heights", "crown_city"]

var world: Node3D

func before_each() -> void:
	world = RedlineCourse.world(self)

func after_each() -> void:
	world.queue_free()

func _fast(id: String, pos: Vector3, speed: float, heading: float = 0.0) -> RedlineCar:
	var c := RedlineCourse.car(world, id, pos, heading)
	await physics_frames(3)
	RedlineCourse.rolling(c, speed)
	await physics_frames(1)
	return c

# ---------------------------------------------------------------- walls

## Speed kept (0..1) `secs` after a car at 83 m/s (300 km/h) meets a wall at `deg`.
func _after_wall(deg: float, x: float) -> float:
	RedlineCourse.wall(world, Vector3(x, 0, 400), Vector3(x, 0, -1500))
	var into := deg_to_rad(deg)
	var c := await _fast("falcata_v10", Vector3(x - 3.0 - 30.0 * sin(into), 0, 0), 83.0, -into)
	var hits: Array[float] = []
	c.wall_hit.connect(func(s: float) -> void: hits.append(s))
	var before := 83.0
	for i in 120:
		await RedlineCourse.drive(self, c, InputFrame.make(1.0), 1)
		if hits.size() > 0 or c.wall_side != 0.0:
			break
		before = c.get_speed()
	await RedlineCourse.drive(self, c, InputFrame.new(), 3)
	var v := c.get_speed() / before
	c.queue_free()
	return v

func test_a_crash_costs_speed_a_brush_does_not() -> void:
	RedlineCourse.flat(world)
	var brush := await _after_wall(1.5, -300.0)
	var clip := await _after_wall(8.0, 0.0)
	var crash := await _after_wall(20.0, 300.0)
	var smash := await _after_wall(40.0, 600.0)
	print("  kept at 300 km/h: brush %.0f%%, 8 deg %.0f%%, 20 deg %.0f%%, 40 deg %.0f%%" % [brush * 100, clip * 100, crash * 100, smash * 100])
	assert_gt(brush, 0.93, "a brush is forgiven")
	assert_lt(clip, 0.86, "a clip is felt")
	assert_gt(clip, 0.6)
	assert_lt(crash, 0.62, "a crash is a crash")
	assert_lt(smash, 0.4, "a smash nearly stops you")

func test_riding_the_wall_is_slow() -> void:
	RedlineCourse.flat(world)
	RedlineCourse.wall(world, Vector3(3, 0, 400), Vector3(3, 0, -3500))
	var c := await _fast("falcata_v10", Vector3(0, 0, 0), 70.0)
	var free := await _fast("falcata_v10", Vector3(-400, 0, 0), 70.0)
	var gas := InputFrame.make(1.0)
	free.set_input(gas)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.8), 240)
	print("  4 s leaning on the wall: %.0f km/h, on the road %.0f" % [c.get_speed() * 3.6, free.get_speed() * 3.6])
	assert_lt(c.get_speed(), free.get_speed() * 0.8)

func test_a_crash_puts_the_nitro_out() -> void:
	RedlineCourse.flat(world)
	RedlineCourse.wall(world, Vector3(6, 0, 400), Vector3(6, 0, -1500))
	var c := await _fast("falcata_v10", Vector3(-6, 0, 0), 80.0, -deg_to_rad(20.0))
	c.add_nitro(1.0, &"test")
	var out: Array[int] = [0]
	c.nitro_ended.connect(func() -> void: out[0] += 1)
	var f := InputFrame.make(1.0)
	f.fire = true
	await RedlineCourse.drive(self, c, f, 60)
	assert_eq(out[0], 1, "out at the wall")
	assert_false(c.nitro_active, "until you press again")

# ---------------------------------------------------------------- stunts

func _ramp_course() -> void:
	RedlineCourse.flat(world)
	var body := RedlineRamps.body([Transform3D(Basis.IDENTITY, Vector3(0, 0, -RAMP_FROM))])
	world.add_child(body)

class Flight:
	var started: Array = []
	var landed: Array = []
	var earned: float = 0.0
	var most: float = 0.0  ## rad turned
	var end_angle: float = 0.0
	var air: float = 0.0
	var walls: int = 0
	var off_line: float = 0.0
	var turned: float = 0.0

func _fly(speed: float, in_air: InputFrame) -> Flight:
	_ramp_course()
	var c := await _fast("falcata_v10", Vector3.ZERO, speed)
	var out := Flight.new()
	c.stunt_started.connect(func(kind: int, dir: int, turns: int, _secs: float) -> void: out.started.append([kind, dir, turns]))
	c.stunt_landed.connect(func(kind: int, turns: int) -> void: out.landed.append([kind, turns]))
	c.wall_hit.connect(func(_s: float) -> void: out.walls += 1)
	c.nitro_gained.connect(func(why: StringName, n: float) -> void: out.earned += n if why == RedlineCar.GAIN_STUNT else 0.0)
	var flew := false
	for i in 600:
		var up := c.air_time > 0.05
		flew = flew or c.air_time > 0.3
		await RedlineCourse.drive(self, c, in_air if up else InputFrame.make(1.0 if c.get_speed() < speed else 0.0), 1)
		out.most = maxf(out.most, absf(c.stunt_angle()))
		out.air = maxf(out.air, c.air_time)
		if flew and c.grounded:
			break
	out.end_angle = c.stunt_angle()
	out.off_line = absf(c.get_kart_position().x)
	out.turned = absf(c.heading)
	c.queue_free()
	return out

func test_steering_in_the_air_is_a_barrel_roll() -> void:
	var f := await _fly(72.0, InputFrame.make(1.0, 1.0))
	print("  260 km/h off a ramp: %.2f s in the air, %s" % [f.air, f.started])
	assert_gt(f.air, 1.0, "real air")
	assert_lt(f.air, 3.0)
	assert_eq(f.started.size(), 1, "one trick a jump")
	assert_eq(f.started[0][0], RedlineCar.STUNT_ROLL)
	assert_eq(f.started[0][1], 1, "to the right")
	assert_gt(f.most, TAU * 0.97, "all the way round")
	assert_eq(f.landed.size(), 1)
	assert_near(f.end_angle, 0.0, 0.01, "wheels down")
	assert_gt(f.earned, 0.1, "pays nitro")
	assert_eq(f.walls, 0)
	assert_lt(f.off_line, 3.0, "flies straight on")
	assert_lt(f.turned, 0.1)

func test_drift_in_the_air_is_a_flat_spin() -> void:
	var inp := InputFrame.make(1.0, -0.4)
	inp.drift = true
	var f := await _fly(72.0, inp)
	assert_eq(f.started.size(), 1)
	assert_eq(f.started[0][0], RedlineCar.STUNT_SPIN)
	assert_eq(f.started[0][1], -1, "to the left")
	assert_gt(f.most, TAU * 0.97)
	assert_eq(f.landed.size(), 1)

func test_faster_means_more_turns_and_hands_off_means_none() -> void:
	var quick := await _fly(105.0, InputFrame.make(1.0, 1.0))
	assert_gt(int(quick.started[0][2]), 1, "a double")
	assert_gt(quick.earned, 0.2)
	var none := await _fly(72.0, InputFrame.make(1.0))
	assert_eq(none.started.size(), 0, "nothing by itself")

func test_a_small_hop_is_no_stunt() -> void:
	RedlineCourse.road(world, 1200.0, 20.0, func(s: float) -> float: return 2.0 * (1.0 - cos(clampf(s - 100.0, 0.0, 120.0) * TAU / 120.0)) * 0.5)
	var c := await _fast("falcata_v10", Vector3.ZERO, 60.0)
	var n: Array[int] = [0]
	c.stunt_started.connect(func(_k: int, _d: int, _t: int, _s: float) -> void: n[0] += 1)
	for i in 400:
		await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.8 if c.air_time > 0.0 else 0.0), 1)
	assert_eq(n[0], 0)

func test_the_car_you_see_turns_over_and_the_one_that_drives_does_not() -> void:
	_ramp_course()
	var c := await _fast("falcata_v10", Vector3.ZERO, 72.0)
	var under := 1.0
	var level := 1.0
	for i in 400:
		await RedlineCourse.drive(self, c, InputFrame.make(1.0, 1.0 if c.air_time > 0.05 else 0.0), 1)
		var v := c.visual as RedlineCarVisual
		under = minf(under, v.shown_up().y)
		level = minf(level, c.body_basis().y.y)
	assert_lt(under, -0.8, "upside down half way")
	assert_gt(level, 0.9, "the hull stays level")

# ---------------------------------------------------------------- the circuits

func test_every_circuit_has_ramps_you_can_land_from() -> void:
	for id in TRACKS:
		var t := RedlineTrack.new()
		t.track_def = load("res://data/redline/tracks/%s.tres" % id)
		add_child(t)
		await physics_frames(2)
		var spots := RedlineRamps.spots(t)
		assert_gt(spots.size(), 1, "%s: at least two" % id)
		for s: Dictionary in spots:
			var i := t.path.index_at(float(s["from"]))
			var lane := float(s["lane"])
			assert_gt(t.path.width_at(i) * 0.5 - absf(lane), RedlineRamps.RULES.width * 0.5, "%s: on the road" % id)
			assert_gt(absf(lane - t.line_offset(i)), RedlineRamps.RULES.width * 0.5 + 0.5, "%s: beside the fast line" % id)
			var c := RedlineCourse.car(t, "falcata_v10", t.path.surface_point(float(s["from"]) - 60.0, lane), t.path.heading_at(float(s["from"]) - 60.0))
			await physics_frames(3)
			RedlineCourse.rolling(c, 72.0)
			var air := 0.0
			var hits: Array[float] = []
			c.wall_hit.connect(func(v: float) -> void: hits.append(v))
			var landed := false
			for k in 260:
				var steer := 0.0
				if c.air_time <= 0.0:  # line up with the ramp like a player would
					var here := t.path.closest(c.get_kart_position(), i)
					var to := t.path.surface_point(minf(t.path.dist_of(here) + 35.0, float(s["from"]) + 40.0), lane) - c.get_kart_position()
					steer = clampf(-c.forward_dir().signed_angle_to(Vector3(to.x, 0, to.z), Vector3.UP) * 5.0, -1.0, 1.0)
				await RedlineCourse.drive(self, c, InputFrame.make(1.0 if c.get_speed() < 72.0 else 0.0, steer), 1)
				air = maxf(air, c.air_time)
				if air > 0.5 and c.grounded:
					landed = true
					break
			print("  %s at %.0f m, lane %.1f: %.2f s in the air, wall hits %s" % [id, s["from"], lane, air, hits])
			assert_gt(air, 0.8, "%s at %.0f: air" % [id, s["from"]])
			assert_true(landed, "%s: comes down" % id)
			assert_true(hits.is_empty() or hits.max() < 5.0, "%s: on the road" % id)
			c.queue_free()
		t.queue_free()
		await physics_frames(1)

## 2.3: catching the side of a ramp used to throw the car across the road at up to 20 m/s.
func test_clipping_a_ramp_never_throws_you_across_the_road() -> void:
	for deg: float in [0.0, 1.0, 2.0, 4.0]:
		for off: float in [2.6, 3.4, 4.2, 5.0]:
			var w := RedlineCourse.world(self)
			RedlineCourse.flat(w)
			w.add_child(RedlineRamps.body([Transform3D(Basis.IDENTITY, Vector3(0, 0, -100))]))
			var a := deg_to_rad(deg)
			var c := RedlineCourse.car(w, "falcata_v10", Vector3(off + 100.0 * tan(a), 0, 0), a)
			await physics_frames(3)
			RedlineCourse.rolling(c, 60.0)
			var side := 0.0
			var slow := 99.0
			var last := c.get_kart_position()
			for i in 34:  # where it really went, a tenth of a second at a time
				await RedlineCourse.drive(self, c, InputFrame.make(0.5), 6)
				var went := (c.get_kart_position() - last) / 0.1
				last = c.get_kart_position()
				side = maxf(side, absf(went.x))
				slow = minf(slow, absf(went.z))
			assert_lt(side, 60.0 * sin(a) + 5.0, "%.0f deg, %.1f m off: sideways" % [deg, off])
			assert_gt(slow, 30.0, "%.0f deg, %.1f m off: never stopped" % [deg, off])
			assert_gt(c.get_speed(), 48.0, "%.0f deg, %.1f m off: and still quick" % [deg, off])
			w.queue_free()
			await physics_frames(1)

## 2.3: at full speed a ramp throws you a hundred metres and more, further than some roads stay straight.
func test_a_flight_goes_round_the_bend_with_the_road() -> void:
	for id: String in ["glacier_pass", "sakura_heights"]:
		var t := RedlineTrack.new()
		t.track_def = load("res://data/redline/tracks/%s.tres" % id)
		add_child(t)
		await physics_frames(2)
		for s: Dictionary in RedlineRamps.spots(t):
			var at := float(s["from"]) - 25.0
			var c := RedlineCourse.car(t, "falcata_v10", t.path.surface_point(at, float(s["lane"])), t.path.heading_at(at))
			await physics_frames(3)
			RedlineCourse.rolling(c, 80.0)
			var hits: Array[float] = []
			c.wall_hit.connect(func(v: float) -> void: hits.append(v))
			var off := 0.0
			var i := t.path.index_at(at)
			for k in 240:
				await RedlineCourse.drive(self, c, InputFrame.make(0.5), 1)
				i = t.path.closest(c.get_kart_position(), i)
				if c.air_time > 0.3:
					off = maxf(off, absf(t.path.lateral(c.get_kart_position(), i)) / (t.path.width_at(i) * 0.5))
				elif off > 0.0 and c.grounded:
					break
			print("  %s at %.0f: up to %.2f of the half width out in the air, hits %s" % [id, s["from"], off, hits])
			assert_gt(off, 0.0, "it flew")
			assert_lt(off, 0.95, "%s at %.0f: stays over the road" % [id, s["from"]])
			assert_eq(hits, [] as Array[float], "%s at %.0f" % [id, s["from"]])
			c.queue_free()
		t.queue_free()
		await physics_frames(1)
