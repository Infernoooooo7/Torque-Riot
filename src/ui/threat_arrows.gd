class_name ThreatArrows
extends Control
## HUD off-screen threat arrows (SPEC §9): an arrow at the screen edge for each nearby rival you
## can't see (behind you or out of frame), brighter when closer. Presentation only.
## 0.11.7 (bigger yard): the range grows with the yard, and an unarmed player also gets a green arrow to
## the nearest active Scrap Crate when it is off screen.

const RANGE := 30.0  ## m
const MAX_ARROWS := 4
const EDGE_MARGIN := 56.0  ## px from the safe-area edge
const SIZE := 22.0
const COLOR := Color(1.0, 0.54, 0.12)
const CRATE_COLOR := Color(0.25, 1.0, 0.4)  ## the crate beams' green

var session: MatchSession
var camera: Camera3D  ## null = the viewport's current camera
var _arrows: Array = []  ## [{"kart": id, "pos": Vector2, "dir": Vector2, "alpha": float}]
var _crate: Dictionary = {}  ## {"crate": id, "pos": Vector2, "dir": Vector2} or empty

## Rival arrow range for this session's yard (scaled like the layout).
static func range_for(p_session: MatchSession) -> float:
	if p_session != null and p_session.arena != null and p_session.arena.has_method("layout_scale"):
		return RANGE * float(p_session.arena.layout_scale())
	return RANGE

## Edge placement for a world point that is off screen; empty when it is on screen (pure).
func _edge(cam: Camera3D, p: Vector3, safe: Rect2) -> Dictionary:
	var behind := cam.is_position_behind(p)
	var sp := cam.unproject_position(p)
	if not behind and safe.has_point(sp):
		return {}
	var centre := safe.get_center()
	var dir := sp - centre
	if behind:
		dir = -dir  # unproject mirrors points behind the lens
	if dir.length() < 0.01:
		dir = Vector2.DOWN
	dir = dir.normalized()
	# Push from the centre to the edge of the safe rect along `dir`.
	var tx := (safe.size.x * 0.5) / maxf(absf(dir.x), 0.001)
	var ty := (safe.size.y * 0.5) / maxf(absf(dir.y), 0.001)
	return {"pos": centre + dir * minf(tx, ty), "dir": dir}

## Arrow to the nearest active crate for an unarmed local player, if it is off screen (pure; tests).
func compute_crate() -> Dictionary:
	var cam := camera if camera != null else get_viewport().get_camera_3d()
	var me := session.local_kart_id if session != null else -1
	if cam == null or me == -1 or not session.karts.has(me) or session.combat == null:
		return {}
	var h := session.combat.hull(me)
	if h == null or h.smashed or h.weapon != &"":
		return {}
	var my_pos := (session.karts[me] as Kart).get_kart_position()
	var best := -1
	var best_d := INF
	for cid: int in session.combat.crates:
		var c: Dictionary = session.combat.crates[cid]
		var d := my_pos.distance_to(c["pos"])
		if c["active"] and d < best_d:
			best_d = d
			best = cid
	if best == -1:
		return {}
	var safe := TouchControls.safe_rect(get_viewport_rect().size).grow(-EDGE_MARGIN)
	var e := _edge(cam, (session.combat.crates[best]["pos"] as Vector3) + Vector3.UP, safe)
	if not e.is_empty():
		e["crate"] = best
	return e

func setup(p_session: MatchSession) -> void:
	session = p_session
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Rivals that get an arrow right now (pure; tests call it).
func compute() -> Array:
	var out: Array = []
	var cam := camera if camera != null else get_viewport().get_camera_3d()
	var me := session.local_kart_id if session != null else -1
	if cam == null or me == -1 or not session.karts.has(me):
		return out
	var vp := get_viewport_rect().size
	var safe := TouchControls.safe_rect(vp).grow(-EDGE_MARGIN)
	var rng := range_for(session)
	var my_pos := (session.karts[me] as Kart).get_kart_position()
	var near: Array = []
	for id in session.combat.live_karts():
		if id == me:
			continue
		var p := (session.karts[id] as Kart).get_kart_position()
		var d := my_pos.distance_to(p)
		if d <= rng:
			near.append([d, id, p])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n: Array in near:
		var e := _edge(cam, n[2] + Vector3.UP * 0.6, safe)
		if e.is_empty():
			continue  # on screen: no arrow needed
		out.append({"kart": n[1], "pos": e["pos"], "dir": e["dir"],
			"alpha": clampf(1.0 - float(n[0]) / rng, 0.25, 1.0)})
		if out.size() >= MAX_ARROWS:
			break
	return out

func _process(_delta: float) -> void:
	if session == null:
		return
	_arrows = compute()
	_crate = compute_crate()
	queue_redraw()

func _draw() -> void:
	if not _crate.is_empty():  # a diamond, so it never reads as a threat chevron
		var cd: Vector2 = _crate["dir"]
		var cp: Vector2 = _crate["pos"]
		var cs := Vector2(-cd.y, cd.x)
		draw_colored_polygon(PackedVector2Array([cp + cd * SIZE, cp + cs * SIZE * 0.6, cp - cd * SIZE * 0.6,
			cp - cs * SIZE * 0.6]), Color(CRATE_COLOR, 0.9))
	for a: Dictionary in _arrows:
		var d: Vector2 = a["dir"]
		var p: Vector2 = a["pos"]
		var side := Vector2(-d.y, d.x)
		var col := Color(COLOR, float(a["alpha"]))
		draw_colored_polygon(PackedVector2Array([p + d * SIZE, p - d * SIZE * 0.6 + side * SIZE * 0.8,
			p - d * SIZE * 0.6 - side * SIZE * 0.8]), col)
