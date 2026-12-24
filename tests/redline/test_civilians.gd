extends TestCase
## REDLINE-TRAFFIC (2.5): ordinary cars on the circuit. They run by the race clock alone, keep out of each
## other, the grid and the ramps; a brush, a ram and a full-speed crash each do what they should; a close
## pass pays; the rivals find their way through.

const LOOK := {RedlineCars.LOOK_KEY: {"car": "falcata_v10"}}

func _init() -> void:
	timeout_s = 120.0

func _session(track: String = "neon_bay", amount: String = "busy", bots: int = 0, extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": Redline.MODE, "track": track, "bots": bots, "seed": 4, "race_laps": 1, "weather": "clear", "traffic": amount}
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Me", "look": LOOK}})
	CombatHarness.script_local_input(s)
	return s

func _circuits() -> Array[String]:
	var out: Array[String] = []
	for d in Redline.tracks():
		if not d.points3.is_empty():
			out.append(str(d.id))
	return out

func test_no_setting_no_traffic() -> void:
	var s := _session("neon_bay", "none")
	assert_true((s.mode as RedlineMode).civilians == null)
	s.queue_free()
	var t := _session("neon_bay", "nonsense")
	assert_true((t.mode as RedlineMode).civilians == null)

func test_the_street_is_the_same_for_everybody() -> void:
	var s := _session()
	var road := s.arena as RedlineTrack
	var a := RedlineCivilians.new(road, 2, 77)
	var b := RedlineCivilians.new(road, 2, 77)
	var c := RedlineCivilians.new(road, 2, 78)
	assert_gt(a.count(), 12)
	assert_gt(a.count(), RedlineCivilians.new(road, 1, 77).count(), "busy is more than light")
	for i in 40:
		a.time += 0.5
	b.time = 20.0
	c.time = 20.0
	var same := true
	var other := false
	for i in a.count():
		same = same and a.place(i, a.time).is_equal_approx(b.place(i, b.time)) and a.kind[i] == b.kind[i] and a.paint[i] == b.paint[i]
		other = other or a.kind[i] != c.kind[i] or not a.place(i, a.time).is_equal_approx(c.place(i, c.time))
	assert_true(same, "same seed, same clock: same street")
	assert_true(other, "another race, another street")

func test_every_circuit_keeps_them_apart_on_the_road_and_off_the_ramps() -> void:
	for id in _circuits():
		var s := _session(id)
		var road := s.arena as RedlineTrack
		var c := (s.mode as RedlineMode).civilians
		var r := RedlineCivilians.RULES
		var ramps := RedlineRamps.spots(road, true)
		var nearest := INF
		var out := -INF
		var on_ramp := 0
		for step in 240:
			c.time = step * 0.75
			for i in c.count():
				var s_i := c.s_of(i)
				var x := c.lat_of(i, s_i)
				out = maxf(out, absf(x) + r.width[c.kind[i]] * 0.5 - road.path.width_at(road.path.index_at(s_i)) * 0.5)
				for q in ramps:
					var along := fposmod(s_i - float(q["from"]) + 4.0, road.path.length)
					if along < RedlineRamps.RULES.length + 8.0 and absf(x - float(q["lane"])) < (RedlineRamps.RULES.width + r.width[c.kind[i]]) * 0.5:
						on_ramp += 1
				for j in i:
					var gap := absf(c.ahead(s_i, j)) - (r.length[c.kind[i]] + r.length[c.kind[j]]) * 0.5
					if gap < 0.0:
						nearest = minf(nearest, absf(x - c.lat_of(j, c.s_of(j))) - (r.width[c.kind[i]] + r.width[c.kind[j]]) * 0.5)
		assert_lt(out, 0.0, "%s: all four wheels on the road" % id)
		assert_eq(on_ramp, 0, "%s: nobody drives into a ramp" % id)
		assert_gt(nearest, 0.1, "%s: m of air between two side by side" % id)
		s.queue_free()
		await get_tree().process_frame

func test_the_start_is_clear() -> void:
	for id in _circuits():
		var s := _session(id)
		var c := (s.mode as RedlineMode).civilians
		c.time = 0.0
		for i in c.count():
			assert_gt(absf(c.ahead(0.0, i)), RedlineCivilians.RULES.clear_to - 1.0, "%s: car %d" % [id, i])
		s.queue_free()
		await get_tree().process_frame

## The car with the straightest, emptiest road ahead (these tests hold the stick still).
func _alone_on_a_straight(c: RedlineCivilians) -> int:
	var best := 0
	var least := INF
	for i in c.count():
		var from := c.s_of(i)
		var bend := absf(angle_difference(c.path.heading_at(from - 20.0), c.path.heading_at(from + 90.0))) * 40.0
		bend += absf(c.lat_of(i, from - 20.0) - c.lat_of(i, from + 90.0))
		for j in c.count():
			bend += 100.0 if j != i and absf(c.ahead(from + 30.0, j)) < 90.0 and absf(c.lat_of(j, from) - c.lat_of(i, from)) < 6.0 else 0.0
		if bend < least:
			least = bend
			best = i
	return best

## My car `back` m behind a car of the street and `beside` m to the side with more road, `faster` m/s quicker.
func _behind(back: float, beside: float, faster: float) -> Dictionary:
	var s := _session()
	var m := s.mode as RedlineMode
	while not m.go:
		await physics_frames(1)
	var log: Array = []
	s.event_applied.connect(func(kind: String, a: Array) -> void:
		if kind.begins_with("civ_") or kind in ["car_wreck", "car_reset"]:
			log.append([kind, a.duplicate()]))
	var c := m.civilians
	var which := _alone_on_a_straight(c)
	var car := s.karts[s.local_kart_id] as RedlineCar
	var path := (s.arena as RedlineTrack).path
	var at := c.s_of(which) - back
	car.respawn_at(path.surface_point(at, c.lat_of(which, at) - signf(c.lat_of(which, at)) * beside), path.heading_at(at))
	await physics_frames(1)
	RedlineCourse.rolling(car, c.speed_of(which) + faster)
	var misses := [0]
	car.near_miss.connect(func(_o: RedlineCar) -> void: misses[0] += 1)
	return {"s": s, "c": c, "car": car, "log": log, "misses": misses, "it": which}

func test_running_into_one_knocks_it_flying_and_costs_speed() -> void:
	var d: Dictionary = await _behind(14.0, 0.0, 28.0)
	var car := d["car"] as RedlineCar
	var c := d["c"] as RedlineCivilians
	var it := int(d["it"])
	var before := car.get_speed()
	for i in 90:
		if not c.driving(it):
			break
		before = car.get_speed()
		await physics_frames(1)
	assert_false(c.driving(it), "hit")
	assert_lt(car.get_speed(), before - 8.0, "m/s lost")
	assert_gt(car.get_speed(), c.speed_of(it), "but still faster than the traffic")
	assert_eq((d["log"] as Array).map(func(e: Array) -> String: return e[0]), ["civ_hit"], "not a wreck at this speed")
	var h := c.hits[it] as RedlineCivilians.Hit
	assert_gt(h.v.z, 2.0, "thrown up (m/s)")
	assert_gt(h.v.x, c.speed_of(it) + 15.0, "and along")
	assert_false(car.is_wrecked())

func test_full_speed_without_nitro_is_a_wreck() -> void:
	var d: Dictionary = await _behind(16.0, 0.0, 70.0)
	await physics_frames(30)
	var kinds := (d["log"] as Array).map(func(e: Array) -> String: return e[0])
	assert_true(kinds.has("civ_hit") and kinds.has("car_wreck"), "%s" % [kinds])
	assert_true((d["car"] as RedlineCar).is_wrecked())

func test_a_brush_only_costs_a_little() -> void:
	var d: Dictionary = await _behind(9.0, 1.6, 22.0)
	var car := d["car"] as RedlineCar
	var before := car.get_speed()
	await physics_frames(45)
	assert_false((d["c"] as RedlineCivilians).driving(d["it"]), "touched")
	assert_gt(car.get_speed(), before * 0.85)
	assert_eq(d["misses"][0], 0, "no near miss for a touch")

func test_a_close_pass_pays() -> void:
	var d: Dictionary = await _behind(12.0, 2.7, 24.0)
	var car := d["car"] as RedlineCar
	car.nitro = 0.0
	await physics_frames(60)
	assert_true((d["c"] as RedlineCivilians).driving(d["it"]), "not touched")
	assert_eq(d["misses"][0], 1)
	assert_gt(car.nitro, RedlineCar.HANDLING.fill_near_miss * 0.9)

func test_a_wide_pass_does_not() -> void:
	var d: Dictionary = await _behind(12.0, 4.6, 24.0)
	await physics_frames(60)
	assert_eq(d["misses"][0], 0)

func test_a_hit_car_is_taken_away_and_comes_back_unseen() -> void:
	var d: Dictionary = await _behind(400.0, 0.0, 0.0)
	var c := d["c"] as RedlineCivilians
	var h := RedlineCivilians.Hit.new()
	h.at = c.time
	h.s = c.s_of(3)
	h.v = Vector3(40, 3, 4)
	c.knock(3, h)
	assert_true(c.shown(3))
	c.time += RedlineCivilians.RULES.lies_s + 0.1
	assert_false(c.shown(3))
	assert_eq(c.ready_again(PackedFloat32Array([c.s_of(3) + 100.0])), PackedInt32Array(), "somebody would see it")
	assert_eq(c.ready_again(PackedFloat32Array([c.s_of(3) + 500.0])), PackedInt32Array([3]))
	c.back(3)
	assert_true(c.driving(3) and c.shown(3))

func test_a_phone_that_was_wrong_about_a_hit_puts_it_right() -> void:
	var s := _session()
	var c := (s.mode as RedlineMode).civilians
	c.time = 5.0
	var h := RedlineCivilians.Hit.new()
	h.at = 5.0
	h.sure = false
	c.knock(2, h)
	c.settle()
	assert_false(c.driving(2), "wait for the host")
	c.time = 5.0 + RedlineCivilians.UNSURE_S + 0.1
	c.settle()
	assert_true(c.driving(2), "it never happened")

func test_a_hit_travels_whole() -> void:
	var h := RedlineCivilians.Hit.new()
	h.at = 3.5
	h.s = 812.0
	h.lat = -2.5
	h.v = Vector3(50, -3, 5)
	h.turn = 2.0
	h.flips = -2
	var a := RedlineCivilians.pack(7, h)
	var b := RedlineCivilians.unpack(a)
	assert_eq(a[0], 7)
	assert_eq([b.at, b.s, b.lat, b.v, b.turn, b.flips, b.sure], [h.at, h.s, h.lat, h.v, h.turn, h.flips, true])

func test_the_rivals_get_through_busy_traffic() -> void:
	for id: String in ["neon_bay", "red_mesa"]:
		var p := RedlinePace.new()
		add_child(p)
		p.start({"track": id, "race_laps": 1, "bot_difficulty": "hard", "traffic": "busy"})
		var hits := [0, 0]
		p.session.event_applied.connect(func(kind: String, _a: Array) -> void:
			hits[0] += 1 if kind == "civ_hit" else 0
			hits[1] += 1 if kind == "car_wreck" else 0)
		while not p.finished():
			await physics_frames(1)
		print("  %s: mean lap %.1f s, %d civilians of %d hit, %d wrecks, %d wall hits, resets %s" % [id, p.mean_lap(), hits[0],
			p.mode.civilians.count(), hits[1], int(p.total(p.wall_hits)), p.resets])
		assert_eq(p.mode.finish_order.size(), 8, "%s: everybody gets home" % id)
		assert_lt(hits[0], 9.0, "%s: they steer round them (eight cars, one lap)" % id)
		assert_lt(hits[1], 2.0, "%s: wrecks" % id)
		assert_gt(p.mode.track().path.length / p.mean_lap(), 42.0, "%s: still racing (m/s)" % id)
		p.queue_free()
		await physics_frames(2)

func _view(c: RedlineCivilians, eye: Transform3D) -> RedlineCivilianView:
	var v := RedlineCivilianView.new()
	add_child(v)
	v.setup(c)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.global_transform = eye
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # or it reports its old place until the next frame
	v._process(0.016)
	return v

func test_a_crashed_car_stays_in_the_picture_where_it_lies() -> void:
	var s := _session()
	var c := (s.mode as RedlineMode).civilians
	c.time = 2.0
	var h := RedlineCivilians.Hit.new()
	h.at = 2.0
	h.s = c.s_of(0)
	h.lat = c.lat_of(0, h.s)
	h.v = Vector3(20, 0, 2)
	c.knock(0, h)
	c.time = 2.0 + RedlineCivilians.RULES.lies_s - 0.5  # its place in the street has long driven on
	var at := c.place(0, c.time)
	var eye := Transform3D(at.basis, at.origin + at.basis.y * 3.0 + at.basis.z * 100.0)
	assert_gt(_view(c, eye).drawn(0), 0.0, "100 m ahead")
	assert_gt(_view(c, Transform3D(at.basis.rotated(at.basis.y, PI), at.origin + at.basis.y * 3.0 - at.basis.z * 8.0)).drawn(0), 0.0, "right in front")
	c.time += 1.0
	assert_eq(_view(c, eye).drawn(0), 0, "taken away")

func test_free_ride_begins_without_a_crash() -> void:
	RedlineCareerHarness.fresh()
	for world: String in ["neon_bay", "costa_alta", "red_mesa"]:
		var s := MatchSession.new()
		add_child(s)
		var settings := RedlineArcade.race("free_ride", world, 5, "normal", "clear", LOOK[RedlineCars.LOOK_KEY], 5)
		settings["mode"] = Redline.MODE
		s.setup(true, settings, {1: {"name": "Me", "look": LOOK}})
		CombatHarness.script_local_input(s)
		assert_true((s.mode as RedlineMode).civilians != null, "Free Ride has traffic")
		var hits := [0]
		s.event_applied.connect(func(kind: String, _a: Array) -> void: hits[0] += 1 if kind == "civ_hit" else 0)
		await physics_frames(40)
		assert_eq(hits[0], 0, world)
		s.queue_free()
		await get_tree().process_frame
	RedlineCareerHarness.restore()

func test_only_free_ride_and_the_chase_have_traffic() -> void:
	for d in RedlineArcade.all():
		assert_eq(RedlineCivilians.wanted({RedlineArcade.KEY: d.id, RedlineCivilians.KEY: "busy"}), 1 if d.id in ["free_ride", "blue_lights"] else 0, d.id)
	for e in RedlineCareer.DEF.events:
		assert_true(RedlineCivilians.RULES.amounts.has(e.traffic), e.id)

func test_every_kind_is_drawn_once_at_the_start_and_empty_layers_are_off() -> void:
	var s := _session()
	var c := (s.mode as RedlineMode).civilians
	c.time = 2.0
	var v := _view(c, Transform3D(Basis.IDENTITY, Vector3(0, 5000, 0)))  # nobody in sight
	var layers := v.find_children("*", "MultiMeshInstance3D", true, false)
	for l: MultiMeshInstance3D in layers:
		assert_eq(l.multimesh.visible_instance_count, 1, "shown to the driver of the graphics once")
	for i in RedlineCivilianView.WARM_FRAMES:
		v._process(0.016)
	for l: MultiMeshInstance3D in layers:
		assert_false(l.visible, "nothing in it, nothing to draw")
