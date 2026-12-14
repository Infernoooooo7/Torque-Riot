class_name Minimap
extends Control
## Top-down minimap (SPEC §9): you (white), rivals (grey or crew colour), Bounty Crown (gold ring),
## Beacon (cyan), Tick Charge holder (orange). Redraws ~15 times a second.

const SIZE := 170.0
const REDRAW_S := 0.066
const COL_ME := Color(1, 1, 1)
const COL_OTHER := Color(0.7, 0.72, 0.78)
const COL_CROWN := Color(1.0, 0.8, 0.2)
const COL_BEACON := Color(0.3, 1.0, 0.95)
const COL_TICK := Color(1.0, 0.35, 0.05)
const COL_CRATE := Color(0.24, 0.86, 0.42)
const CRATE_DOT := 3.5

var session: MatchSession
var _t: float = 0.0

## Race (owner, 0.12.2): you are a green dot, every rival a white dot; crates turn gold there so they
## never look like you.
const RACE_ME := Color(0.2, 1.0, 0.35)
const RACE_RIVAL := Color(1, 1, 1)
const RACE_CRATE := Color(1.0, 0.78, 0.2)
const RACE_ME_DOT := 5.5
const TRACK_EVERY := 4  ## centreline samples per minimap point
const TRACK_WIDTH := 5.0
const COL_TRACK := Color(1, 1, 1, 0.28)
const COL_START := Color(1, 1, 1, 0.9)

func setup(p_session: MatchSession) -> void:
	session = p_session
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = REDRAW_S
		queue_redraw()

func to_map(p: Vector3) -> Vector2:
	var half := session.arena.tiles * session.arena.tile_size * 0.5
	return Vector2((p.x / half * 0.5 + 0.5) * SIZE, (p.z / half * 0.5 + 0.5) * SIZE)

## Dot colour for a kart: race — you green, rivals white; crews — team colours; else white/grey.
func kart_color(id: int) -> Color:
	if session.arena is RaceTrack:
		return RACE_ME if id == session.local_kart_id else RACE_RIVAL
	if session.mode is CrewBrawl:
		return CrewBrawl.team_color(int((session.mode as CrewBrawl).teams.get(id, 0)))
	return COL_ME if id == session.local_kart_id else COL_OTHER

## What the map shows right now (tests read this): [{"id", "kind"}...]
func markers() -> Array:
	var out: Array = []
	for id: int in session.karts:
		var k: Kart = session.karts[id]
		if k.disabled:
			continue
		out.append({"id": id, "kind": "me" if id == session.local_kart_id else "kart"})
		if id == session.mode.crown:
			out.append({"id": id, "kind": "crown"})
		if id == session.combat.tick_holder:
			out.append({"id": id, "kind": "tick"})
	if session.mode is BeaconHold:
		out.append({"id": (session.mode as BeaconHold).holder, "kind": "beacon"})
	for cid: int in session.combat.crates:
		if session.combat.crates[cid]["active"]:
			out.append({"id": cid, "kind": "crate"})
	for sid: int in session.combat.shield_pickups:
		out.append({"id": sid, "kind": "shield"})
	return out

func _draw() -> void:
	if session == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.25), false, 2.0)
	var t := session.arena as RaceTrack
	if t != null:  # race: the circuit
		var pts := PackedVector2Array()
		for i in range(0, t.path.count(), TRACK_EVERY):
			pts.append(to_map(t.path.positions[i]))
		pts.append(pts[0])
		draw_polyline(pts, COL_TRACK, TRACK_WIDTH, true)
		var a := to_map(t.path.pos_at(0.0) - t.path.right_at(0) * t.track_def.road_width * 0.5)
		var b := to_map(t.path.pos_at(0.0) + t.path.right_at(0) * t.track_def.road_width * 0.5)
		draw_line(a, b, COL_START, 2.0)
	if session.mode is BeaconHold:
		draw_circle(to_map((session.mode as BeaconHold).beacon_pos), 6.0, COL_BEACON)
	for sid: int in session.combat.shield_pickups:  # where to get a shield
		var sp := to_map((session.combat.shield_pickups[sid] as Node3D).global_position)
		draw_circle(sp, CRATE_DOT + 0.5, CombatSystem.SHIELD_COLOR)
	for cid: int in session.combat.crates:  # where to get a weapon
		var c: Dictionary = session.combat.crates[cid]
		if c["active"]:
			var cp := to_map(c["pos"])
			draw_rect(Rect2(cp - Vector2.ONE * CRATE_DOT, Vector2.ONE * CRATE_DOT * 2.0), RACE_CRATE if t != null else COL_CRATE)
	for id: int in session.karts:
		var k: Kart = session.karts[id]
		if k.disabled:
			continue
		var p := to_map(k.get_kart_position())
		var col := kart_color(id)
		if k.ghost:
			col.a = 0.4
		var r := 4.5 if id == session.local_kart_id else 3.5
		if t != null and id == session.local_kart_id:
			r = RACE_ME_DOT
			draw_circle(p, r + 1.5, Color(0, 0, 0, 0.6))  # an outline: you stand out on the track line
		draw_circle(p, r, col)
		if id == session.mode.crown:
			draw_arc(p, 8.0, 0.0, TAU, 16, COL_CROWN, 2.5)
		if id == session.combat.tick_holder:
			draw_arc(p, 11.0, 0.0, TAU, 16, COL_TICK, 2.0)
