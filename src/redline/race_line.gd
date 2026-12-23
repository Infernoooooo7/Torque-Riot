class_name RedlineRaceLine
extends RefCounted
## What a rival knows about a circuit: the fast line, how sharp it is, how much of each bend is left,
## and the speeds a given car can plan. Built once per track and shared by the whole field.

const META := &"redline_race_line"
const CURVE_SPAN := 8.0  ## m either side a curvature is measured over
const BEND := 0.0022  ## 1/m: straighter than this isn't a bend (450 m radius)
const NODE := 12.0  ## m between the nodes of the line we make ourselves
const SWEEPS := 160
const TOP := 200.0  ## m/s: no limit
const FLIGHT_MAX := 120  ## samples a jump is followed
const FLIGHT_SIDE := 2.5  ## m a jump may come down beside the line
const FLIGHT_EASE := 0.97
const NEVER := 0.0001  ## 1/m

var path: TrackPath
var count: int = 0
var step: float = 2.0  ## m between samples
var offsets: PackedFloat32Array = []  ## m right of the centre: the fast line
var half: PackedFloat32Array = []  ## m either side of the centre a car's centre may use
var rights: PackedVector3Array = []  ## level unit vector to the right of the road
var curve: PackedFloat32Array = []  ## 1/m along the line, + = bends right
var road_curve: PackedFloat32Array = []  ## 1/m of the road itself
var lean: PackedFloat32Array = []  ## sine of the bank, + = right side lower
var bend_left: PackedFloat32Array = []  ## rad still to turn in the bend this sample is in (0 on straights)

static func of(track: RaceTrack) -> RedlineRaceLine:
	if not track.has_meta(META):
		track.set_meta(META, RedlineRaceLine.new(track))
	return track.get_meta(META)

func _init(track: RaceTrack) -> void:
	path = track.path
	count = path.count()
	step = path.length / count
	var room := RedlineDriver.DRIVING.car_room
	for i in count:
		half.append(width_at(path, i) * 0.5 - room)
		rights.append(path.right_at(i))
	if track.has_method(&"line_offset"):
		for i in count:
			offsets.append(clampf(float(track.call(&"line_offset", i)), -half[i], half[i]))
	else:
		_make_line()
	var pts := PackedVector3Array()
	for i in count:
		pts.append(path.positions[i] + path.right_at(i) * offsets[i])
	curve = _curvature(pts)
	road_curve = _curvature(path.positions)
	for i in count:
		lean.append(sin(deg_to_rad(float(path.call(&"bank_at", i)))) if path.has_method(&"bank_at") else 0.0)
	bend_left.resize(count)
	var left := 0.0
	for k in range(count * 2 - 1, -1, -1):  # twice round, so a bend over the start line is whole
		var i := k % count
		var c := curve[i]
		if absf(c) < BEND:
			left = 0.0
		else:
			if left != 0.0 and signf(left) != signf(c):
				left = 0.0
			left += c * step
		bend_left[i] = left

static func width_at(p: TrackPath, i: int) -> float:
	return float(p.call(&"width_at", i)) if p.has_method(&"width_at") else p.def.road_width

func at(i: int) -> int:
	return i % count if i >= 0 else posmod(i, count)

func _curvature(pts: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var k := maxi(1, roundi(CURVE_SPAN / step))
	for i in count:
		var a := pts[posmod(i - k, count)]
		var b := pts[i]
		var c := pts[(i + k) % count]
		var u := Vector2(b.x - a.x, b.z - a.z)
		var v := Vector2(c.x - b.x, c.z - b.z)
		out.append(u.angle_to(v) / maxf(0.1, (u.length() + v.length()) * 0.5))
	return out

## Tracks without a racing line: bend the path as little as the width allows (each node moves to where
## the curve through its neighbours is fairest).
func _make_line() -> void:
	var every := maxi(1, roundi(NODE / step))
	var m := count / every
	var at_i := PackedInt32Array()
	var p := PackedVector2Array()
	var e := PackedFloat32Array()
	for k in m:
		var i := k * count / m
		at_i.append(i)
		e.append(0.0)
		p.append(Vector2(path.positions[i].x, path.positions[i].z))
	for _s in SWEEPS:
		for k in m:
			var i := at_i[k]
			var want := (4.0 * (p[(k - 1 + m) % m] + p[(k + 1) % m]) - p[(k - 2 + m) % m] - p[(k + 2) % m]) / 6.0
			var r := path.right_at(i)
			var c := path.positions[i]
			e[k] = clampf((want.x - c.x) * r.x + (want.y - c.z) * r.z, -half[i], half[i])
			p[k] = Vector2(c.x + r.x * e[k], c.z + r.z * e[k])
	for k in m:
		var from := at_i[k]
		var to := at_i[k + 1] if k < m - 1 else count
		for i in range(from, to):
			offsets.append(clampf(cubic_interpolate(e[k], e[(k + 1) % m], e[(k - 1 + m) % m], e[(k + 2) % m],
				float(i - from) / (to - from)), -half[i], half[i]))

## The fastest this car may be at every sample: what each bend allows, and braking in time for the
## next one. `on_road` = keeping to a lane instead of the line.
func speeds(car: RedlineCar, brake_use: float, on_road: bool = false) -> PackedFloat32Array:
	var h := RedlineCar.HANDLING
	var g := RedlineHandling.G
	var d := RedlineDriver.DRIVING
	var care := 1.0 - d.wet_care * car.wet
	var grip := car.stats.grip * car.grip_mult * care
	var bends := road_curve if on_road else curve
	var out := PackedFloat32Array()
	var slowest := 0
	for i in count:
		var c := absf(bends[i])
		var v := TOP
		if c > NEVER:
			v = h.corner_speed(grip, 1.0 / c)
			var bank := signf(bends[i]) * lean[i] * h.bank_help
			if absf(bank) > 0.01:
				v = h.corner_speed(maxf(grip * h.grip_floor, grip + bank / h.lateral_mult(v)), 1.0 / c)
			v = minf(v, TOP)
		out.append(v)
	_calm_jumps(out)
	for i in count:
		if out[i] < out[slowest]:
			slowest = i
	var brakes := car.stats.brake_g * g * minf(1.0, car.grip_mult) * brake_use * care
	for k in range(1, count):  # backwards from the slowest bend, all the way round
		var i := posmod(slowest - k, count)
		var next := out[(i + 1) % count]
		if out[i] <= next:
			continue
		# What the tyres hold sideways they can't also brake with.
		var side := absf(bends[i]) * next * next / maxf(1.0, grip * g * h.lateral_mult(next))
		var a := brakes * sqrt(h.lateral_mult(next)) * sqrt(maxf(0.1, 1.0 - side * side))
		out[i] = minf(out[i], sqrt(next * next + 2.0 * a * step))
	return out

## A car in the air goes straight on while the road doesn't: over crests it would leave, no faster than
## lands it on the road.
func _calm_jumps(v: PackedFloat32Array) -> void:
	var h := RedlineCar.HANDLING
	var g := RedlineHandling.G
	var hold := g * (h.gravity + h.stick_g)
	for i in count:
		var dy := path.dirs[i].y
		var falls := (dy - path.dirs[(i + 1) % count].y) / step  # 1/m the road drops away with
		if falls <= NEVER or v[i] * v[i] * falls <= hold:
			continue
		while v[i] * v[i] * falls > hold:
			var y := 0.0
			var side := 0.0
			var turned := 0.0
			var x := 0.0
			for k in range(1, FLIGHT_MAX):  # until the arc meets the road
				var j := (i + k) % count
				x += step
				y = path.positions[i].y + dy * x - 0.5 * g * h.gravity * x * x / (v[i] * v[i])
				if y <= path.positions[j].y and k > 2:
					break
				turned += curve[j] * step
				side += turned * step
			if absf(side) <= FLIGHT_SIDE:
				break
			v[i] *= FLIGHT_EASE

## Lap time (s) those speeds would give with unlimited power: a floor for tests.
func ideal_time(v: PackedFloat32Array, top: float) -> float:
	var t := 0.0
	for i in count:
		t += step / minf(v[i], top)
	return t
