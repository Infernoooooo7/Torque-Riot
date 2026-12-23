class_name RedlineArcadeGates
extends Node3D
## The lit frames over the road an arcade game counts at, and where they stand.

const HEIGHT := 6.6
const SIDE := 1.0  ## m outside the barrier
const SKIP_START := 160.0  ## m after the start line without one
const BEAM := 1.9  ## m high
const LETTERS := 0.0135  ## m per pixel of a 96 px letter
const GLOW := 1.7
const ZONE := 0.2  ## share of a stretch kept free at its ends, so two never stand together
const BEND := 400.0  ## how much a bend counts against a place
const EVERY := 4  ## samples between the places tried
const FAR := 650.0
const FONT := "res://assets/fonts/sairastencilone/SairaStencilOne-Regular.ttf"

## m from the start line: one in each equal part of the lap, at the end of its straightest run-up.
static func places(t: RedlineTrack, rules: RedlineArcadeDef) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var path := t.path
	var n := rules.gates_per_lap
	if rules.gate_every > 0.0:
		n = maxi(2, roundi(path.length / rules.gate_every))
	if n <= 0:
		return out
	var line := RedlineRaceLine.of(t)
	var part := (path.length - SKIP_START) / n
	var back := int(rules.gate_run_up / line.step)
	for g in n:
		var from := path.index_at(SKIP_START + part * (g + ZONE))
		var to := path.index_at(SKIP_START + part * (g + 1.0 - ZONE))
		var best := (from + to) / 2
		var most := -INF
		for i in range(from, to, EVERY):
			if t.covered_at(i):
				continue
			var straight := 0.0
			for k in range(0, back, EVERY):
				straight += 1.0 / (1.0 + absf(line.road_curve[line.at(i - k)]) * BEND)
			if straight > most + 0.01:
				most = straight
				best = i
		out.append(path.dist_of(best))
	return out

static func make(t: RedlineTrack, rules: RedlineArcadeDef, at: PackedFloat32Array) -> RedlineArcadeGates:
	var root := RedlineArcadeGates.new()
	root.name = "ArcadeGates"
	var text := TextMesh.new()
	text.text = rules.gate_title
	text.font = load(FONT)
	text.font_size = 96
	text.pixel_size = LETTERS
	text.depth = 0.05
	text.curve_step = 1.5
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(rules.gate_color.r * GLOW + 0.15, rules.gate_color.g * GLOW + 0.15, rules.gate_color.b * GLOW + 0.15)
	text.material = tm
	for s in at:
		var i := t.path.index_at(s)
		var g := Node3D.new()
		g.transform = Transform3D(Basis(Vector3.UP, t.path.heading_at(s)), t.path.positions[i])
		root.add_child(g)
		_show(g, _frame(t.wall_line(i) + SIDE, rules.gate_color))
		_show(g, text).position = Vector3(0, HEIGHT + BEAM * 0.5 - 0.3, 0.45)
	return root

static func _show(g: Node3D, m: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.visibility_range_end = FAR
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)
	return mi

## Two slim masts, a dark beam with a light strip above and below, and a camera over each lane.
static func _frame(half: float, glow: Color) -> ArrayMesh:
	var dark := Color(0.05, 0.055, 0.065, 0.45)
	var lit := Color(glow.r, glow.g, glow.b, 0.4)
	var parts: Array = []
	for side: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(0.5, HEIGHT + BEAM - 0.3, 0.6)), RedlineKit.at(side * half, (HEIGHT + BEAM - 0.3) * 0.5, 0), dark, 0.0, 0.7])
		parts.append([RedlineKit.box(Vector3(0.18, HEIGHT - 0.6, 0.18)), RedlineKit.at(side * (half - 0.3), HEIGHT * 0.5, 0.3), lit, 3.0])
		parts.append([RedlineKit.box(Vector3(1.0, 0.5, 1.4)), RedlineKit.at(side * half, 0.25, 0), Color(0.5, 0.5, 0.5, 0.9)])
		parts.append([RedlineKit.box(Vector3(0.5, 0.42, 0.8)), RedlineKit.at(side * half * 0.4, HEIGHT - 0.62, 0.15), dark, 0.0, 0.5])
		parts.append([RedlineKit.box(Vector3(0.26, 0.26, 0.08)), RedlineKit.at(side * half * 0.4, HEIGHT - 0.62, 0.57), lit, 2.0])
	parts.append([RedlineKit.box(Vector3(half * 2.0, BEAM, 0.8)), RedlineKit.at(0, HEIGHT + BEAM * 0.5 - 0.3, 0), dark, 0.0, 0.4])
	for y: float in [HEIGHT - 0.34, HEIGHT + BEAM - 0.26]:
		parts.append([RedlineKit.box(Vector3(half * 2.0 + 0.1, 0.12, 0.9)), RedlineKit.at(0, y, 0), lit, 3.0])
	return RedlineKit.build(parts)
