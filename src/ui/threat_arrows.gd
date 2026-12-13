class_name ThreatArrows
extends Control
## HUD off-screen threat arrows (SPEC §9): an arrow at the screen edge for each nearby rival you
## can't see (behind you or out of frame), brighter when closer. Presentation only.

const RANGE := 30.0  ## m
const MAX_ARROWS := 4
const EDGE_MARGIN := 56.0  ## px from the safe-area edge
const SIZE := 22.0
const COLOR := Color(1.0, 0.54, 0.12)

var session: MatchSession
var camera: Camera3D  ## null = the viewport's current camera
var _arrows: Array = []  ## [{"kart": id, "pos": Vector2, "dir": Vector2, "alpha": float}]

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
	var centre := safe.get_center()
	var my_pos := (session.karts[me] as Kart).get_kart_position()
	var near: Array = []
	for id in session.combat.live_karts():
		if id == me:
			continue
		var p := (session.karts[id] as Kart).get_kart_position()
		var d := my_pos.distance_to(p)
		if d <= RANGE:
			near.append([d, id, p])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n: Array in near:
		var p: Vector3 = n[2] + Vector3.UP * 0.6
		var behind := cam.is_position_behind(p)
		var sp := cam.unproject_position(p)
		if not behind and safe.has_point(sp):
			continue  # on screen: no arrow needed
		var dir := sp - centre
		if behind:
			dir = -dir  # unproject mirrors points behind the lens
		if dir.length() < 0.01:
			dir = Vector2.DOWN
		dir = dir.normalized()
		# Push from the centre to the edge of the safe rect along `dir`.
		var tx := (safe.size.x * 0.5) / maxf(absf(dir.x), 0.001)
		var ty := (safe.size.y * 0.5) / maxf(absf(dir.y), 0.001)
		out.append({"kart": n[1], "pos": centre + dir * minf(tx, ty), "dir": dir,
			"alpha": clampf(1.0 - float(n[0]) / RANGE, 0.25, 1.0)})
		if out.size() >= MAX_ARROWS:
			break
	return out

func _process(_delta: float) -> void:
	if session == null:
		return
	_arrows = compute()
	queue_redraw()

func _draw() -> void:
	for a: Dictionary in _arrows:
		var d: Vector2 = a["dir"]
		var p: Vector2 = a["pos"]
		var side := Vector2(-d.y, d.x)
		var col := Color(COLOR, float(a["alpha"]))
		draw_colored_polygon(PackedVector2Array([p + d * SIZE, p - d * SIZE * 0.6 + side * SIZE * 0.8,
			p - d * SIZE * 0.6 - side * SIZE * 0.8]), col)
