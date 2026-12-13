extends Node
## Soak test: plays one full match of the Practice scene (autodrive + bots) headless at full speed and
## reports what a phone player would hit. Map dressing (animals, scenery) is forced on.
##   $GODOT --headless --path . --fixed-fps 60 res://tools/soak/soak.tscn -- --map=jungle [--seconds=190]
## Prints SOAK {json}: events counted, karts out of bounds / fallen / stuck, wall-clock ms per tick
## (headless: CPU only, no rendering; the Performance TIME_* monitors are unreliable here).

const STUCK_S := 6.0  ## a kart that moves < 1 m in this long, while not wrecked, is stuck
var _counts := {}
var _stuck := {}  ## kart_id -> [last_pos, seconds_still]
var _stuck_reports: Array = []
var _out_of_bounds: Array = []
var _fallen: Array = []
var _session: MatchSession
var _ticks := 0
var _seconds := 190.0
var _usec_max := 0
var _usec_sum := 0
var _frame_ms: PackedFloat32Array = []
var _last_tick_us := 0
var _hitches: Array = []
const HITCH_MS := 12.0  ## a tick this slow on the container would be a visible stutter on a phone

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			_seconds = a.substr(10).to_float()
	GreyboxArena.force_dressing = true
	var scene: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(scene)
	_session = scene.get("session")
	_session.event_applied.connect(func(k: String, _a: Array) -> void:
		_counts[k] = int(_counts.get(k, 0)) + 1)

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_ticks += 1
	var half := _session.arena.tiles * _session.arena.tile_size * 0.5
	for id: int in _session.karts:
		var k := _session.karts[id] as Kart
		var h := _session.combat.hull(id)
		var p := k.get_kart_position()
		if not is_finite(p.x) or p.y < -5.0:
			_fallen.append([id, _ticks, p])
		elif maxf(absf(p.x), absf(p.z)) > half + 2.0:
			_out_of_bounds.append([id, _ticks, p])
		if h != null and not h.smashed:
			var st: Array = _stuck.get(id, [p, 0.0])
			if (st[0] as Vector3).distance_to(p) < 1.0:
				st[1] = float(st[1]) + delta
				if float(st[1]) >= STUCK_S and float(st[1]) - delta < STUCK_S:
					_stuck_reports.append([id, _ticks / 60.0, p])
			else:
				st = [p, 0.0]
			_stuck[id] = st
	if _last_tick_us != 0:  # wall clock between ticks = everything the engine did for one frame
		_frame_ms.append((t0 - _last_tick_us) / 1000.0)
		if _frame_ms[-1] > HITCH_MS:
			_hitches.append("%.1fs:%.0fms" % [_ticks / 60.0, _frame_ms[-1]])
	_last_tick_us = t0
	var dt := Time.get_ticks_usec() - t0
	_usec_max = maxi(_usec_max, dt)
	_usec_sum += dt
	if _ticks >= int(_seconds * 60.0) or (_session.mode != null and _session.mode.over):
		_report()

func _report() -> void:
	set_physics_process(false)
	var r := {"map": _session.arena.theme.id, "sim_s": _ticks / 60.0, "events": _counts,
		"stuck": _stuck_reports.slice(0, 10).map(func(x: Array) -> String: return "k%d@%.0fs %s" % [x[0], x[1], str(x[2].snapped(Vector3.ONE))]),
		"stuck_count": _stuck_reports.size(), "out_of_bounds": _out_of_bounds.size(), "fallen": _fallen.size(),
		"first_oob": str(_out_of_bounds[0]) if not _out_of_bounds.is_empty() else "",
		"frame_ms": _stats(_frame_ms), "hitches": _hitches.slice(0, 12), "hitch_count": _hitches.size(),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "objects": Performance.get_monitor(Performance.OBJECT_COUNT)}
	print("SOAK ", JSON.stringify(r))
	get_tree().quit(0)

static func _stats(v: PackedFloat32Array) -> String:
	var s := v.duplicate()
	s.sort()
	var tot := 0.0
	for x in s:
		tot += x
	return "avg %.2f p99 %.2f max %.2f" % [tot / maxf(1.0, s.size()), s[int(s.size() * 0.99)] if s.size() > 0 else 0.0, s[-1] if s.size() > 0 else 0.0]
