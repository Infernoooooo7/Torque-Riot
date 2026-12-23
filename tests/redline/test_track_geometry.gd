extends TestCase
## REDLINE tracks (docs/redline/CONTRACT.md, "Track"): real 3D circuits that are smooth to drive at
## 110 m/s, stay inside sane limits and know a bridge from the road under it.

const MIN_RADIUS := 32.0  ## hairpins the car physics likes are 25-40 m on the line; the centre stays above this
const MAX_SLOPE := 0.16
const MAX_BANK := 12.0
const MIN_WIDTH := 14.0
const CLEARANCE := 6.0  ## m between a road and one that crosses over it
const STEP_MAX := 0.012  ## m: how far a probe on the road may be from the smooth curve
const KINK_MAX := 1.0  ## deg the ground normal may turn per 2 m

func _circuits() -> Array[RedlineTrackDef]:
	return Redline.tracks().filter(func(d: RedlineTrackDef) -> bool: return not d.points3.is_empty())

func _between(v: float, lo: float, hi: float, msg: String) -> void:
	assert_true(v >= lo and v <= hi, "%s (%.2f not in %.2f..%.2f)" % [msg, v, lo, hi])

func _track(d: RedlineTrackDef) -> RedlineTrack:
	var t := RedlineTrack.new()
	t.track_def = d
	add_child(t)
	return t

func test_there_are_circuits_with_worlds() -> void:
	assert_gt(_circuits().size(), 0, "3D circuits")
	for d in _circuits():
		assert_true(ResourceLoader.exists("res://src/redline/world/%s.gd" % d.environment), "%s: its own world" % d.id)
		assert_true(load("res://data/redline/worlds/%s.tres" % d.environment) is RedlineWorldLook, "%s: its own light" % d.id)

func test_geometry_is_sane() -> void:
	for d in _circuits():
		var p := TrackPath.new(d)
		_between(p.length, 2200.0, 3800.0, "%s: length" % d.id)
		var low_r := INF
		var steep := 0.0
		var bank := 0.0
		var narrow := INF
		var kink := 0.0
		for i in p.count():
			low_r = minf(low_r, p.radius_at(i))
			steep = maxf(steep, absf(p.dirs[i].y))
			bank = maxf(bank, absf(p.bank_at(i)))
			narrow = minf(narrow, p.width_at(i))
			kink = maxf(kink, absf(p.curvatures[i] - p.curvatures[(i + 1) % p.count()]))
		assert_gt(low_r, MIN_RADIUS, "%s: tightest bend" % d.id)
		assert_lt(steep, MAX_SLOPE, "%s: steepest slope" % d.id)
		assert_lt(bank, MAX_BANK, "%s: steepest bank" % d.id)
		assert_gt(narrow, MIN_WIDTH, "%s: narrowest road" % d.id)
		assert_lt(kink, 0.002, "%s: curvature changes smoothly" % d.id)

func test_the_road_never_runs_into_itself() -> void:
	for d in _circuits():
		var p := TrackPath.new(d)
		var n := p.count()
		var bad := 0
		for i in range(0, n, 6):
			for j in range(i + 6, n, 6):
				if mini(j - i, n - j + i) * p.length / n < 120.0:
					continue
				var a := p.positions[i]
				var b := p.positions[j]
				var room := (p.width_at(i) + p.width_at(j)) * 0.5 + d.runoff * 2.0 + 1.0
				if Vector2(a.x - b.x, a.z - b.z).length() < room and absf(a.y - b.y) < CLEARANCE:
					bad += 1
		assert_eq(bad, 0, "%s: crossings have headroom" % d.id)

func test_closest_knows_a_bridge_from_the_road_below() -> void:
	for d in _circuits():
		var p := TrackPath.new(d)
		var wrong := 0
		for i in range(0, p.count(), 5):
			for x: float in [-0.45, 0.0, 0.45]:
				var q := p.surface_point(p.dists[i], p.width_at(i) * x) + Vector3.UP * 0.5
				var got := p.closest(q)
				if mini(posmod(got - i, p.count()), posmod(i - got, p.count())) > 4:
					wrong += 1
		assert_eq(wrong, 0, "%s: every point finds its own road, without a hint" % d.id)

func test_bridges_exist_to_be_told_apart() -> void:
	var p := TrackPath.new(Redline.track("neon_bay"))
	var over := 0
	for i in range(0, p.count(), 4):
		for j in range(0, p.count(), 4):
			if p.positions[i].y > p.positions[j].y + CLEARANCE and Vector2(p.positions[i].x - p.positions[j].x, p.positions[i].z - p.positions[j].z).length() < 4.0:
				over += 1
	assert_gt(over, 0, "Neon Bay's expressway crosses over the start straight")

func test_the_surface_is_smooth_at_speed() -> void:
	for d in _circuits():
		var t := _track(d)
		await physics_frames(2)
		var space := t.get_world_3d().direct_space_state
		var p := t.path
		var worst := 0.0
		var turn := 0.0
		var holes := 0
		var last := Vector3.ZERO
		for k in range(0, int(p.length), 1):
			var x := 3.0 * sin(k * 0.01)
			var want := p.surface_point(float(k) + 0.37, x)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(want + Vector3.UP * 1.5, want + Vector3.DOWN * 1.5, 1, _ramps(t)))
			if hit.is_empty():
				holes += 1
				continue
			worst = maxf(worst, absf((hit["position"] as Vector3).y - want.y))
			var nrm: Vector3 = hit["normal"]
			if last != Vector3.ZERO:
				turn = maxf(turn, rad_to_deg(last.angle_to(nrm)))
			last = nrm
		assert_eq(holes, 0, "%s: no holes in the road" % d.id)
		assert_lt(worst, STEP_MAX, "%s: no steps" % d.id)
		assert_lt(turn, KINK_MAX, "%s: no kinks" % d.id)
		t.queue_free()

func test_walls_are_solid_all_the_way_round() -> void:  # and tall: cars hop low rails over crests
	for d in _circuits():
		var t := _track(d)
		await physics_frames(2)
		var space := t.get_world_3d().direct_space_state
		var missed := 0
		var off := 0.0
		for i in range(0, t.path.count(), 3):
			for side: float in [-1.0, 1.0]:
				var high := t.path.positions[i] + Vector3.UP * 5.5
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(high, high + t.path.right_at(i) * side * 30.0, 1, _ramps(t))).is_empty():
					missed += 1
				var from := t.path.positions[i] + t.path.up_at(i)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + t.path.across_at(i) * side * 30.0, 1, _ramps(t)))
				if hit.is_empty():
					missed += 1
					print("no wall: ", d.id, " sample ", i, " side ", side, " bank ", t.path.bank_at(i))
				else:
					off = maxf(off, absf(absf(t.path.lateral(hit["position"], i)) - t.wall_line(i)))
		assert_eq(missed, 0, "%s: no gaps in the barriers" % d.id)
		assert_lt(off, 0.35, "%s: they stand where wall_gap() says" % d.id)
		t.queue_free()

func test_grid_is_on_the_road_in_two_columns() -> void:
	for d in _circuits():
		var t := _track(d)
		var pts := t.get_spawn_points()
		assert_eq(pts.size(), NetConstants.MAX_KARTS, "a slot for everyone")
		for i in pts.size():
			var k := t.path.closest(pts[i])
			assert_lt(absf(t.path.lateral(pts[i], k)), t.path.width_at(k) * 0.5 - 1.5, "%s: slot %d on the road" % [d.id, i])
			assert_lt(absf(pts[i].y - t.path.positions[k].y), 0.6, "on the ground")
			assert_gt(t.path.dist_of(k), t.path.length * 0.9, "behind the line")
			if i >= 2:
				_between(pts[i].distance_to(pts[i - 2]), 8.5, 9.5, "9 m rows")
		assert_gt(pts[0].distance_to(pts[1]), 6.0, "two columns")
		t.queue_free()

func test_racing_line_stays_inside_and_is_faster() -> void:
	for d in _circuits():
		var t := _track(d)
		var p := t.path
		var line := t.racing_line()
		assert_eq(line.size(), p.count(), "one point per sample")
		var out := 0
		var on_centre := 0.0
		var on_line := 0.0
		for i in p.count():
			if absf(p.lateral(line[i], i)) > p.width_at(i) * 0.5 - 1.5:
				out += 1
			on_centre += 1.0 / minf(90.0, sqrt(16.0 * p.radius_at(i)))
			on_line += 1.0 / minf(90.0, sqrt(16.0 * t._racing().radii[i]))
			if i % 200 == 0:
				_between(t.line_speed(i), 20.0, 141.0, "%s: a speed that makes sense" % d.id)
		assert_eq(out, 0, "%s: the line keeps off the edges" % d.id)
		assert_lt(on_line, on_centre * 0.985, "%s: quicker round the lap than the centre of the road" % d.id)
		assert_gt(t.line_speed(0, 2.5) + 0.01, t.line_speed(0, 1.0), "more grip, more speed")
		t.queue_free()

func test_tunnels_and_replay_cameras() -> void:
	for d in _circuits():
		var t := _track(d)
		for q in d.pieces("tunnel"):
			assert_true(t.in_tunnel(t.path.pos_at(float(q["from"]) + 40.0) + Vector3.UP), "%s: under a roof" % d.id)
		assert_false(t.in_tunnel(t.path.pos_at(0.0) + Vector3.UP), "%s: the start is in the open" % d.id)
		assert_gt(t.tv_points().size(), 20, "cameras round the lap")
		for c in t.tv_points():
			assert_gt(c.y, t.path.positions[t.path.closest(c)].y + 1.0, "above the road")
		t.queue_free()

## The stunt ramps standing on the road are not the road (test_stunts.gd checks them).
func _ramps(t: RedlineTrack) -> Array[RID]:
	var ramps := t.get_node_or_null(RedlineRamps.NODE)
	var out: Array[RID] = []
	if ramps != null:
		for b in ramps.find_children("*", "StaticBody3D", true, false):
			out.append((b as StaticBody3D).get_rid())
	return out
