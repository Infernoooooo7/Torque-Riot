class_name RedlineCivilians
extends RefCounted
## Ordinary traffic on the circuit (2.5). Where a car is follows from the race clock alone, so every phone
## sees the same street without a byte sent. What the race does to it is told: "civ_hit" when somebody
## runs into one, "civ_back" when it may drive again. It is not a physics body: a racing car asks meet()
## every tick, on the host and, for the player's own car, on their phone as well.

const RULES: RedlineCivilianRules = preload("res://data/redline/civilians.tres")
const KEY := "traffic"  ## settings: one of RULES.amounts
const UNSURE_S := 1.0  ## s a phone waits for the host to agree that a car was hit
const LOOK := 14.0  ## m: nearer than this a car is looked at closely
const OVER := 0.35  ## m a car may pass above another's roof

var path: TrackPath
var time: float = 0.0  ## s on the race clock, < 0 before GO
var kind: PackedInt32Array = []
var lane: PackedInt32Array = []
var paint: PackedColorArray = []
var hits: Dictionary = {}  ## car -> Hit, while it isn't driving
var _from: PackedFloat32Array = []  ## m at time 0
var _lanes: Array[PackedFloat32Array] = []  ## m right of the middle, per lane and path sample
var _half: PackedFloat32Array = []
var _was: Dictionary = {}  ## racer -> {car: m along the road it was ahead last tick}
var _hint: Dictionary = {}  ## racer -> path sample
var _now: PackedFloat32Array = []  ## s_of() of all of them at _now_at
var _now_at: float = NAN

## A car that was run into.
class Hit:
	var at: float  ## race clock
	var s: float
	var lat: float
	var v: Vector3  ## m/s along the road, to the right, up
	var turn: float  ## rad/s about its own up
	var flips: int
	var sure: bool = true  ## the host said so

## An arcade game says for itself how much there is.
static func wanted(settings: Dictionary) -> int:
	var game := RedlineArcade.of(settings)
	return amount_of({KEY: game.traffic} if game != null else settings)

static func amount_of(settings: Dictionary) -> int:
	return maxi(0, RULES.amounts.find(str(settings.get(KEY, ""))))

func _init(track: RaceTrack, amount: int, seed_value: int) -> void:
	path = track.path
	var line := RedlineRaceLine.of(track)
	_half = line.half
	_make_lanes(track)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "traffic"])
	var free := path.length - RULES.clear_from - RULES.clear_to
	var n := mini(RULES.most, roundi(free / 1000.0 * RULES.per_km[amount]))
	for i in n:  # evenly over the road, lanes in turn: no lane ever holds two in one place
		kind.append(rng.rand_weighted(RULES.weights))
		lane.append(i * 3 % RULES.lanes.size())
		paint.append(RULES.colors[rng.randi() % RULES.colors.size()])
		_from.append(RULES.clear_from + free * (i + rng.randf_range(0.2, 0.8)) / n)

func count() -> int:
	return kind.size()

## Where each lane runs: its share of the road, and past a ramp all of them beside it.
func _make_lanes(track: RaceTrack) -> void:
	var r := RULES
	var ramps: Array[Dictionary] = []
	if track is RedlineTrack and (track as RedlineTrack).is_3d():
		ramps = RedlineRamps.spots(track as RedlineTrack, true)
	var n := path.count()
	for l in r.lanes.size():
		var want := PackedFloat32Array()
		for i in n:
			var room := _half[i] + RedlineDriver.DRIVING.car_room - r.edge_room
			var x := r.lanes[l] * room
			for q in ramps:
				var to := fposmod(path.dists[i] - float(q["from"]) + r.ramp_reach, path.length)
				if to > r.ramp_reach * 2.0 + RedlineRamps.RULES.length:
					continue
				var side := signf(float(q["lane"]))
				var inner := side * float(q["lane"]) - RedlineRamps.RULES.width * 0.5 - r.ramp_room  # as far as we may go to that side
				var share := l / (r.lanes.size() - 1.0)
				x = lerpf(-room, inner, share) if side > 0.0 else lerpf(-inner, room, share)
			want.append(x)
		var out := PackedFloat32Array()
		out.resize(n)
		var reach := maxi(1, int(r.ease_m * 0.5 / (path.length / n)))
		var sum := 0.0
		for k in range(-reach, reach + 1):
			sum += want[posmod(k, n)]
		for i in n:
			out[i] = sum / (reach * 2 + 1)
			sum += want[posmod(i + reach + 1, n)] - want[posmod(i - reach, n)]
		_lanes.append(out)

# ------------------------------------------------------------------ where they are

func driving(i: int) -> bool:
	return not hits.has(i)

func speed_of(i: int) -> float:
	return RULES.lane_speed[lane[i]]

func s_of(i: int, at: float = NAN) -> float:
	return fposmod(_from[i] + speed_of(i) * (time if is_nan(at) else at), path.length)

func lat_of(i: int, s: float) -> float:
	var k := path.index_at(s)
	var n := path.count()
	var t := clampf(fposmod(s - path.dists[k], path.length) / (path.length / n), 0.0, 1.0)
	return lerpf(_lanes[lane[i]][k], _lanes[lane[i]][(k + 1) % n], t)

## The car's place and pose on the road, driving or thrown about, at `at` on the race clock.
func place(i: int, at: float) -> Transform3D:
	if not hits.has(i):
		var s := s_of(i, at)
		var x := lat_of(i, s)
		var sway := atan2(lat_of(i, s + 6.0) - x, 6.0)
		var xf := _on_road(s, x)
		return Transform3D(xf.basis * Basis(Vector3.UP, -sway), xf.origin)
	var h: Hit = hits[i]
	var t := maxf(0.0, at - h.at)
	var slid := (1.0 - exp(-RULES.drag * t)) / RULES.drag
	var s := h.s + h.v.x * slid
	var room := _half[path.index_at(s)]
	var xf := _on_road(s, clampf(h.lat + h.v.y * slid, -room, room))
	var secs := 2.0 * h.v.z / RedlineHandling.G  # in the air
	var high := maxf(0.0, h.v.z * t - 0.5 * RedlineHandling.G * t * t)
	var over := TAU * h.flips * (clampf(t / secs, 0.0, 1.0) if secs > 0.0 else 1.0)
	var mid := RULES.height[kind[i]] * 0.5
	var turned := Basis(Vector3.UP, h.turn * slid) * Basis(Vector3.BACK, over)
	return Transform3D(xf.basis * turned, xf.origin + xf.basis.y * (high + mid) - xf.basis * turned * Vector3.UP * mid)

func _on_road(s: float, x: float) -> Transform3D:
	var i := path.index_at(s)
	var side := path.across_at(i).lerp(path.across_at((i + 1) % path.count()), clampf(fposmod(s - path.dists[i], path.length) * path.count() / path.length, 0.0, 1.0)).normalized()
	var back := -path.dir_at(s).normalized()
	var up := back.cross(side).normalized()
	return Transform3D(Basis(side, up, side.cross(up)), path.surface_point(s, x))

## Where all of them are now, m round the lap (worked out once for every value of `time`).
func now() -> PackedFloat32Array:
	if _now_at != time:
		_now_at = time
		_now.resize(count())
		for i in _now.size():
			_now[i] = fposmod(_from[i] + RULES.lane_speed[lane[i]] * time, path.length)
	return _now

## m from `s` forward to car i, -length/2..length/2.
func ahead(s: float, i: int) -> float:
	return fposmod(now()[i] - s + path.length * 0.5, path.length) - path.length * 0.5

## m along the road to the nearest car that is in this lane (`x` m right of the middle).
func gap_at(s: float, x: float) -> float:
	var out := INF
	for i in count():
		var far := absf(ahead(s, i))
		if far < out and driving(i) and absf(lat_of(i, s_of(i)) - x) < (RedlineCar.HANDLING.hull_width + RULES.width[kind[i]]) * 0.5 + OVER:
			out = far
	return out

# ------------------------------------------------------------------ a racing car among them

## What the street does to a racing car this tick: `vt` in, `vt` out. Tells the car (near_miss,
## civilian_hit); a hit car leaves the street here and now.
func meet(car: RedlineCar, pos: Vector3, vt: Vector3) -> Vector3:
	var i := path.closest(pos, int(_hint.get(car, -1)))
	if pos.distance_to(path.positions[i]) > path.width_at(i) + LOOK:  # it was put somewhere else
		i = path.closest(pos)
	_hint[car] = i
	var s := path.dists[i] + (pos - path.positions[i]).dot(path.dirs[i])
	if not _was.has(car):
		_was[car] = {}
	var was: Dictionary = _was[car]
	var all := now()
	var length := path.length
	for k in all.size():
		var far := absf(all[k] - s)
		if minf(far, absf(length - far)) > LOOK or hits.has(k):
			if not was.is_empty():
				was.erase(k)
			continue
		var at := place(k, time)
		var off := at.origin - pos
		var f := -at.basis.z
		var along := off.dot(f)
		var side := off.dot(at.basis.x)
		var over := (pos - at.origin).dot(at.basis.y) > RULES.height[kind[k]] + OVER
		var rel := vt - f * speed_of(k)
		var deep := (RedlineCar.HANDLING.hull_width + RULES.width[kind[k]]) * 0.5 - absf(side)
		var long := (RedlineCar.HANDLING.hull_length + RULES.length[kind[k]]) * 0.5 - absf(along)
		if deep > 0.0 and long > 0.0 and not over:
			vt = _touch(car, k, at, along, side, deep, vt, rel)
			was.erase(k)
			continue
		if float(was.get(k, -1.0)) > 0.0 and along <= 0.0:
			car.pass_close(maxf(0.0, -deep) if not over else 0.0, rel.dot(f))
		was[k] = along
	return vt

func _touch(car: RedlineCar, k: int, at: Transform3D, along: float, side: float, deep: float, vt: Vector3, rel: Vector3) -> Vector3:
	var r := RULES
	var f := -at.basis.z
	var closing := rel.dot(f) * (1.0 if along >= 0.0 else -1.0)
	var to := 1.0 if side >= 0.0 else -1.0
	var h := Hit.new()
	h.at = time
	h.s = s_of(k)
	h.lat = lat_of(k, h.s)
	if deep < r.side_deep or closing <= 0.0:  # brushed past it
		var push := rel.dot(at.basis.x) * to
		vt -= at.basis.x * to * (maxf(0.0, push) + r.side_push)
		vt *= r.side_keep
		h.v = Vector3(speed_of(k), to * (r.side_push + absf(push)), 0.0)
		h.turn = -to * 1.2
		car.meet_civilian(k, h, absf(push) + r.side_push, false)
	else:
		var level := RedlineMode.strength(car)
		vt -= f * signf(along) * closing * (1.0 - r.ram_keep[level])
		var up := minf(r.knock_up_max, closing * r.knock_up)
		h.v = Vector3(speed_of(k) + signf(along) * closing * r.knock, to * closing * r.knock_side, up)
		h.turn = to * minf(5.0, closing * 0.07)
		h.flips = r.flip_from.filter(func(from: float) -> bool: return closing >= from).size() * int(to)
		car.meet_civilian(k, h, closing, level == 0 and closing >= r.wreck_from)
	return vt

# ------------------------------------------------------------------ off the street and back

func knock(i: int, h: Hit) -> void:
	hits[i] = h

func back(i: int) -> void:
	hits.erase(i)

## A phone: what our own car hit but the host never confirmed drives on.
func settle() -> void:
	for i: int in hits.keys():
		var h: Hit = hits[i]
		if not h.sure and time - h.at > UNSURE_S:
			hits.erase(i)

## Lies there still, or was taken away already.
func shown(i: int) -> bool:
	return not hits.has(i) or time - (hits[i] as Hit).at < RULES.lies_s

## Host: hit cars that may drive again, with nobody near enough to see it happen.
func ready_again(racers: PackedFloat32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in hits:
		if shown(i):
			continue
		var clear := true
		for s in racers:
			clear = clear and absf(ahead(s, i)) > RULES.back_clear
		if clear:
			out.append(i)
	return out

func forget(car: RedlineCar) -> void:
	_was.erase(car)
	_hint.erase(car)

static func pack(i: int, h: Hit) -> Array:
	return [i, h.at, h.s, h.lat, h.v, h.turn, h.flips]

static func unpack(a: Array) -> Hit:
	var h := Hit.new()
	h.at = a[1]
	h.s = a[2]
	h.lat = a[3]
	h.v = a[4]
	h.turn = a[5]
	h.flips = a[6]
	return h
