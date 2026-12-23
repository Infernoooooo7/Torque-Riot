class_name RedlinePortals
extends Node3D
## Free Ride's ways out: twice a lap a ring of light over one side of the road, with the next world
## turning inside it. The other side stays free, so driving on is as easy as driving through.

const PER_LAP := 2
const RADIUS := 3.0  ## m: inside of the ring
const UP := 2.7  ## m from the road to its middle
const KERB := 3.7  ## m from the road's edge to its middle
const FROM: Array[float] = [0.28, 0.7]  ## share of the lap each is looked for in
const TO: Array[float] = [0.52, 0.95]
const EVERY := 3  ## samples between the places tried
const RUN_UP := 200.0  ## m that should be straight before it
const BEND := 400.0  ## how much a bend counts against a place
const GATE_CLEAR := 75.0  ## m
const RAMP_BEFORE := 45.0  ## m kept clear in front of a ramp
const RAMP_AFTER := 140.0  ## m behind its foot: where cars come down
const FAR := 900.0
const SHADER := "res://src/shaders/redline/portal.gdshader"
const GLOW := 2.6

var spots: Array[Dictionary] = []  ## {"s": m from the line, "lane": m right of the middle}
var _discs: Array[ShaderMaterial] = []
var _names: Array[TextMesh] = []

static func places(t: RedlineTrack, gates: PackedFloat32Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var line := RedlineRaceLine.of(t)
	var l := t.path.length
	var ramps := RedlineRamps.spots(t, true)
	var back := int(RUN_UP / line.step)
	for n in PER_LAP:
		var best := -1
		var most := -INF
		for i in range(t.path.index_at(l * FROM[n]), t.path.index_at(l * TO[n]), EVERY):
			var s := t.path.dist_of(i)
			var score := 0.0
			for k in range(0, back, EVERY):
				score += 1.0 / (1.0 + absf(line.road_curve[line.at(i - k)]) * BEND)
			for g in gates:
				if absf(_from_to(s, g, l)) < GATE_CLEAR:
					score -= back
			for r in ramps:
				var past := _from_to(float(r["from"]), s, l)
				if past > -RAMP_BEFORE and past < RAMP_AFTER:
					score -= back
			if t.covered_at(i) or t.covered_at(i - 10) or t.covered_at(i + 10):
				score -= back
			if score > most:
				most = score
				best = i
		var side := -1.0 if line.offsets[best] > 0.0 else 1.0  # away from the fast line
		out.append({"s": t.path.dist_of(best), "lane": side * (t.path.width_at(best) * 0.5 - KERB)})
	return out

static func _from_to(a: float, b: float, l: float) -> float:
	return fposmod(b - a + l * 0.5, l) - l * 0.5

func setup(t: RedlineTrack, gates: PackedFloat32Array, glow: Color) -> void:
	name = "Portals"
	spots = places(t, gates)
	if not GreyboxArena.wants_dressing():
		return
	var ring := TorusMesh.new()
	ring.inner_radius = RADIUS
	ring.outer_radius = RADIUS + 0.34
	ring.rings = 56
	ring.ring_segments = 8
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(glow.r * GLOW + 0.4, glow.g * GLOW + 0.4, glow.b * GLOW + 0.4)
	ring.material = lit
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (RADIUS + 1.6) * 2.0
	for p in spots:
		var s := float(p["s"])
		var g := Node3D.new()
		g.transform = Transform3D(Basis(Vector3.UP, t.path.heading_at(s)), t.path.surface_point(s, float(p["lane"])) + Vector3.UP * UP)
		add_child(g)
		_show(g, ring).rotation.x = PI * 0.5
		var m := ShaderMaterial.new()
		m.shader = load(SHADER)
		m.set_shader_parameter("glow", glow)
		m.set_shader_parameter("ring", RADIUS / (RADIUS + 1.6))
		_show(g, quad).material_override = m
		_discs.append(m)
		var text := TextMesh.new()
		text.font = load(RedlineArcadeGates.FONT)
		text.font_size = 96
		text.pixel_size = 0.011
		text.depth = 0.04
		text.curve_step = 1.5
		text.material = lit
		_show(g, text).position = Vector3(0, RADIUS + 1.25, 0)
		_names.append(text)

func _show(g: Node3D, m: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.visibility_range_end = FAR
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)
	return mi

func lead_to(def: RedlineTrackDef) -> void:
	for m in _discs:
		m.set_shader_parameter("picture", MenuArt.pic("rl_" + str(def.id)))
	for n in _names:
		n.text = def.display_name.to_upper()
