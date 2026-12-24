class_name RedlineMinimap
extends Minimap
## Minimap for REDLINE's circuits: fitted to the track's real extent, height-shaded, and drawn lowest
## first so a bridge visibly passes over the road below. The track is recorded once; only the dots move.

const PAD := 12.0
const SHARP := 2  ## picture pixels per screen unit (phones scale the HUD up)
const EVERY := 3  ## centreline samples per point
const CHUNK := 6  ## points per height-sorted stroke
const LINE_W := 6.0
const EDGE_W := 10.0
const EDGE_COLOR := Color(0.02, 0.03, 0.05, 0.75)
const LOW := Color(0.62, 0.68, 0.78)
const HIGH := Color(1.0, 1.0, 1.0, 1.0)
const ME := Color(0.18, 0.9, 1.0)
const RIVAL := Color(1.0, 0.54, 0.12)
const PATROL: Array[Color] = [Color(1.0, 0.16, 0.14), Color(0.25, 0.5, 1.0)]
const PATROL_MS := 260
const LEADER := Color(1.0, 0.84, 0.3)

var road: Control
var view: SubViewport  ## the road is drawn once into a picture: one draw call a frame instead of a hundred
var _origin := Vector2.ZERO
var _scale: float = 1.0
var _hint: int = -1
var _arrow := PackedVector2Array([Vector2(0, -10), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)])

func setup(p_session: MatchSession) -> void:
	super.setup(p_session)
	custom_minimum_size = Vector2.ZERO
	road = Control.new()
	road.name = "Road"
	road.mouse_filter = Control.MOUSE_FILTER_IGNORE
	road.draw.connect(_draw_road)
	view = SubViewport.new()
	view.name = "RoadPicture"
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.add_child(road)
	add_child(view)
	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.texture = view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.show_behind_parent = true
	add_child(picture)
	resized.connect(_fit)
	_fit()

func path() -> TrackPath:
	var t := session.arena as RaceTrack if session != null else null
	return t.path if t != null else null

func _fit() -> void:
	var p := path()
	if p == null or p.count() == 0:
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in p.positions:
		lo = lo.min(Vector2(q.x, q.z))
		hi = hi.max(Vector2(q.x, q.z))
	var room := size - Vector2.ONE * PAD * 2.0
	_scale = minf(room.x / maxf(hi.x - lo.x, 1.0), room.y / maxf(hi.y - lo.y, 1.0))
	_origin = size * 0.5 - (lo + hi) * 0.5 * _scale
	road.size = size
	road.scale = Vector2.ONE * SHARP
	view.size = Vector2i(size * SHARP)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	road.queue_redraw()

func to_map(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) * _scale + _origin

func _draw_road() -> void:
	var p := path()
	if p == null:
		return
	var n := p.count()
	var lo := INF
	var hi := -INF
	for q in p.positions:
		lo = minf(lo, q.y)
		hi = maxf(hi, q.y)
	var strokes: Array = []  # [height, points]
	var step := EVERY * CHUNK
	for i in range(0, n, step):
		var pts := PackedVector2Array()
		var top := -INF
		for k in range(0, step + EVERY * 2, EVERY):
			var q := p.positions[(i + k) % n]
			pts.append(to_map(q))
			top = maxf(top, q.y)
		strokes.append([top, pts])
	strokes.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for s: Array in strokes:
		var pts: PackedVector2Array = s[1]
		var c := LOW.lerp(HIGH, clampf((float(s[0]) - lo) / maxf(hi - lo, 1.0), 0.0, 1.0) if hi - lo > 1.0 else 1.0)
		road.draw_polyline(pts.slice(1, -1), EDGE_COLOR, EDGE_W, true)  # shorter than the line: no dark joints
		road.draw_polyline(pts, c, LINE_W * 0.7, true)
	var at := p.pos_at(0.0)
	var r := p.right_at(0)
	var a := to_map(at)
	var side := Vector2(r.x, r.z) * 9.0
	road.draw_line(a - side, a + side, Color(1.0, 0.25, 0.15), 4.0, true)

func _draw() -> void:
	if session == null:
		return
	var race := session.mode as RaceMode
	var chase := session.mode as RedlineBlueLights
	var flash := PATROL[Time.get_ticks_msec() / PATROL_MS % 2]
	var lead: int = race.positions()[0] if race != null and not race.positions().is_empty() else -1
	for id: int in session.karts:
		var k: Kart = session.karts[id]
		if k.disabled or id == session.local_kart_id:
			continue
		var p := to_map(k.get_kart_position())
		draw_circle(p, 6.5, EDGE_COLOR, true, -1.0, true)
		draw_circle(p, 4.8, flash if chase != null and chase.is_unit(id) else LEADER if id == lead else RIVAL, true, -1.0, true)
	var me: Kart = session.karts.get(session.local_kart_id)
	if me != null and not me.disabled:
		draw_set_transform(to_map(me.get_kart_position()), -me.heading, Vector2.ONE)
		draw_circle(Vector2.ZERO, 12.0, EDGE_COLOR, true, -1.0, true)
		draw_colored_polygon(_arrow, ME)
