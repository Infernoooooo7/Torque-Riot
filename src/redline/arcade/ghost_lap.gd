class_name RedlineGhostLap
extends RefCounted
## One lap as it was driven: where the car stood, how it leaned, and how far round it was. The best one on each
## circuit is kept on this phone.

const DIR := "user://ghosts_redline"
const STRIDE := 9  ## t, x, y, z, quaternion, m round the lap
const LONGEST_S := 1200.0

static var dir: String = DIR

var car: String = ""
var paint: String = ""
var time: float = 0.0
var pace: bool = false  ## nobody's lap: a car that keeps to a time
var data: PackedFloat32Array = []
var _hint: int = 0
var _far_hint: int = 0

func add(t: float, at: Transform3D, far: float) -> void:
	var q := at.basis.get_rotation_quaternion()
	data.append_array([t, at.origin.x, at.origin.y, at.origin.z, q.x, q.y, q.z, q.w, far])

func count() -> int:
	return data.size() / STRIDE

## The sample at or before `value` in column `col`, starting from where the last search ended.
func _find(value: float, col: int, hint: int) -> int:
	var i := clampi(hint, 0, maxi(0, count() - 2))
	while i > 0 and data[i * STRIDE + col] > value:
		i -= 1
	while i < count() - 2 and data[(i + 1) * STRIDE + col] <= value:
		i += 1
	return i

func pose(t: float) -> Transform3D:
	_hint = _find(t, 0, _hint)
	var a := _hint * STRIDE
	var b := mini(_hint + 1, count() - 1) * STRIDE
	var k := clampf((t - data[a]) / maxf(0.0001, data[b] - data[a]), 0.0, 1.0)
	var p := Vector3(data[a + 1], data[a + 2], data[a + 3]).lerp(Vector3(data[b + 1], data[b + 2], data[b + 3]), k)
	var q := Quaternion(data[a + 4], data[a + 5], data[a + 6], data[a + 7]).normalized()
	return Transform3D(Basis(q.slerp(Quaternion(data[b + 4], data[b + 5], data[b + 6], data[b + 7]).normalized(), k)), p)

## s into the lap it was `far` m round.
func time_at(far: float) -> float:
	_far_hint = _find(far, STRIDE - 1, _far_hint)
	var a := _far_hint * STRIDE
	var b := mini(_far_hint + 1, count() - 1) * STRIDE
	var step := data[b + STRIDE - 1] - data[a + STRIDE - 1]
	return lerpf(data[a], data[b], clampf((far - data[a + STRIDE - 1]) / step, 0.0, 1.0) if step > 0.0 else 0.0)

## A car that takes the fast line round in exactly `lap_s`: every stretch as much slower as the whole.
static func pace_car(track: RaceTrack, c: RedlineCar, lap_s: float) -> RedlineGhostLap:
	var line := RedlineRaceLine.of(track)
	var v := line.speeds(c, RedlineDriver.DRIVING.brake_use)
	var slower := lap_s / line.ideal_time(v, c.stats.top_speed)
	var pts := PackedVector3Array()
	for i in line.count:
		pts.append(line.path.positions[i] + line.rights[i] * line.offsets[i])
	var g := RedlineGhostLap.new()
	g.pace = true
	g.time = lap_s
	g.car = str(c.spec.id)
	g.paint = c.spec.default_paint.to_html(false)
	var t := 0.0
	for i in line.count + 1:
		var k := i % line.count
		var ahead := pts[(k + 1) % line.count] - pts[posmod(k - 1, line.count)]
		var up := ahead.cross(line.rights[k]).normalized() * -1.0
		if up.y < 0.0:
			up = -up
		g.add(t, Transform3D(Basis.looking_at(ahead.normalized(), up), pts[k]), i * line.step)
		t += line.step / minf(v[k], c.stats.top_speed) * slower
	return g

static func path_for(track_id: String) -> String:
	return dir.path_join(track_id.validate_filename() + ".lap")

func save(track_id: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path_for(track_id), FileAccess.WRITE)
	if f != null:
		f.store_var({"car": car, "paint": paint, "time": time, "data": data})

## The lap kept for this circuit; null when there is none, or what is there isn't one.
static func read(track_id: String) -> RedlineGhostLap:
	if not FileAccess.file_exists(path_for(track_id)):
		return null
	var f := FileAccess.open(path_for(track_id), FileAccess.READ)
	var v: Variant = f.get_var() if f != null else null
	if not v is Dictionary:
		return null
	var d: Dictionary = v
	if not d.get("time") is float or not d.get("car") is String or not d.get("data") is PackedFloat32Array:
		return null
	var g := RedlineGhostLap.new()
	g.time = d["time"]
	g.data = d["data"]
	if not is_finite(g.time) or g.time <= 0.0 or g.time > LONGEST_S or g.count() < 2 or g.data.size() % STRIDE != 0:
		return null
	for x in g.data:
		if not is_finite(x):
			return null
	var look := RedlineCars.sanitize_look({"car": d["car"], "paint": str(d.get("paint", ""))})
	g.car = look["car"]
	g.paint = look["paint"]
	return g

static func forget(track_id: String) -> void:
	if FileAccess.file_exists(path_for(track_id)):
		DirAccess.remove_absolute(path_for(track_id))
