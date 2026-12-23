extends Node
## Finds the places for the stunt ramps of the REDLINE circuits and writes them into data/redline/tracks.
##   godot --headless --path . res://tools/redline/ramps.tscn -- [--track=a,b] [--land_deg=18 ...] [--write]

const EVERY := 10.0  ## m between the places tried
const LANES: Array[float] = [0.0, 1.5, 3.0]  ## m in from the road's edge
const STEP_S := 0.05  ## s per step of a tried flight
const MIN_AIR := 1.2  ## s at the middle speed (uphill a ramp is no fun)
const OVER_NEAR := 22.0  ## m (level) within which a road above is in the way

var r: RedlineStuntRules = load("res://data/redline/stunts.tres")

func _ready() -> void:
	var tracks: PackedStringArray = ["neon_bay", "costa_alta", "glacier_pass", "red_mesa", "sakura_heights", "crown_city"]
	var write := false
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv[0] == "track":
			tracks = kv[1].split(",")
		elif kv[0] == "write":
			write = true
		elif kv.size() > 1:
			if kv[0] == "speeds":
				r.try_speeds.assign(Array(kv[1].split(",")).map(func(x: String) -> float: return float(x)))
			else:
				r.set(kv[0], float(kv[1]))
	for id in tracks:
		var file := "res://data/redline/tracks/%s.tres" % id
		var d: RedlineTrackDef = load(file)
		d.set_pieces = d.set_pieces.filter(func(q: Dictionary) -> bool: return str(q["kind"]) != "ramp")
		var t := RedlineTrack.new()
		t.track_def = d
		add_child(t)
		await get_tree().physics_frame
		var main := spots(t, r.per_lap, r.apart)
		var all := spots(t, r.per_lap_all, r.apart_all, main)
		for q in all:
			var piece := {"kind": &"ramp", "from": snappedf(q["at"], 0.1), "to": snappedf(float(q["at"]) + r.length, 0.1), "lane": snappedf(q["lane"], 0.01)}
			if not main.has(q):
				piece["extra"] = true
			d.set_pieces.append(piece)
			print("%s %s score %.1f" % [id, piece, q["score"]])
		if write:
			ResourceSaver.save(d, file)
		t.queue_free()
	get_tree().quit()

func spots(t: RedlineTrack, want: int, apart: float, keep: Array[Dictionary] = []) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var s := r.from_start
	while s < t.path.length - r.from_start:
		for side: float in [-1.0, 1.0]:
			var i := t.path.index_at(s)
			var edge := t.path.width_at(i) * 0.5 - r.width * 0.5 - RedlineRamps.flank(r.height) * 0.5
			for inwards: float in LANES:
				var score := _score(t, s, side * (edge - inwards))
				if score > 0.0:
					found.append({"at": s, "lane": side * (edge - inwards), "score": score})
					break
		s += EVERY
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"] or (a["score"] == b["score"] and a["at"] < b["at"]))
	var out: Array[Dictionary] = keep.duplicate()
	for f in found:
		if out.size() >= want:
			break
		if out.all(func(o: Dictionary) -> bool: return absf(float(o["at"]) - float(f["at"])) >= apart):
			out.append(f)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	return out

## 0 = no ramp here; more = straighter road before and after.
func _score(t: RedlineTrack, s: float, lane: float) -> float:
	var p := t.path
	var i := p.index_at(s)
	var gap := absf(lane - t.line_offset(i)) - r.width * 0.5
	var lip_gap := absf(lane - t.line_offset(p.index_at(s + r.length))) - r.width * 0.5
	if minf(gap, lip_gap) < r.line_gap:
		return 0.0
	var before := p.dir_at(s - r.run_up)
	var dir := p.dir_at(s + r.length * 0.5)
	var bent := before.angle_to(dir)
	if bent > deg_to_rad(r.run_up_deg):
		return 0.0
	var lip := p.surface_point(s + r.length, lane) + Vector3.UP * r.height
	var climb := atan(r.height * (1.0 - pow(1.0 - 1.0 / (RedlineRamps.FRAMES - 1.0), r.curve)) * (RedlineRamps.FRAMES - 1.0) / r.length)
	var road := p.surface_point(s + r.length, lane) - p.surface_point(s + r.length * 0.8, lane)
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	climb += atan2(road.y, Vector2(road.x, road.z).length())
	var worst := 0.0
	for v in r.try_speeds:
		var turned := _flight(t, lip, fwd * cos(climb) * v + Vector3.UP * sin(climb) * v, s + r.length, MIN_AIR if v == r.try_speeds[1] else 0.0)
		if turned < 0.0:
			return 0.0
		worst = maxf(worst, turned)
	return 1.0 / (0.05 + worst + bent * 0.5) + minf(gap, 3.0) * 0.5

## Follow a car off the lip. -1 = it hits something or misses the road, else rad the road has turned.
func _flight(t: RedlineTrack, from: Vector3, v: Vector3, s: float, least: float) -> float:
	var p := t.path
	var g := RedlineHandling.G * RedlineCar.HANDLING.gravity
	var at := from
	var hint := p.index_at(s)
	for k in int(5.0 / STEP_S):
		at += v * STEP_S
		v.y -= g * STEP_S
		hint = p.closest(at, hint)
		if t.covered_at(hint) or absf(p.lateral(at, hint)) > p.width_at(hint) * 0.5 - r.land_room or _road_above(t, at, hint):
			return -1.0
		if at.y <= p.positions[hint].y + p.across_at(hint).y * p.lateral(at, hint) + 0.1:
			if k * STEP_S < least:
				return -1.0
			var turned := Vector2(v.x, v.z).angle_to(Vector2(p.dirs[hint].x, p.dirs[hint].z))
			return absf(turned) if absf(turned) < deg_to_rad(r.land_deg) else -1.0
	return -1.0

## Another stretch of the circuit crossing over this one (a deck, a bridge).
func _road_above(t: RedlineTrack, at: Vector3, here: int) -> bool:
	var p := t.path
	var n := p.count()
	for i in range(0, n, 6):
		var q := p.positions[i]
		if absf(q.x - at.x) < OVER_NEAR and absf(q.z - at.z) < OVER_NEAR and q.y > p.positions[here].y + 3.0 \
				and q.y < at.y + r.headroom and mini(absi(i - here), n - absi(i - here)) > 60:
			return true
	return false
