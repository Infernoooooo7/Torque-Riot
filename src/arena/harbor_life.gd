class_name HarborLife
extends RefCounted
## Things that move in the yard so it doesn't feel dead (owner play-test, 0.6.3): containers swinging
## under the gantry cranes, a cargo ship sliding past on the water, steam vents, spinning amber
## warning beacons on container stacks, and a rain + harbor ambience loop. Presentation only;
## nothing here touches the simulation.

const CRANE_X: Array[float] = [-18.0, 60.0]  ## cranes that carry a container (see HarborDressing)
const CRANE_TROLLEY_OFFSET := 2.0  ## m along the boom from the crane origin
const CARGO_LOW := 7.0  ## m, lowest point of the hanging container
const CARGO_HIGH := 17.0
const CABLE_TOP := 24.0
const CARGO_PERIOD := 16.0  ## s for a full lower + raise
const SHIP_Z_FROM_EDGE := 115.0  ## m out over the water
const SHIP_SPAN := 520.0  ## m it travels before looping
const SHIP_TIME := 160.0  ## s per pass
const VENTS: Array[Vector3] = [Vector3(-37, 0, 18), Vector3(37, 0, -22), Vector3(-20, 0, -37)]
const BEACONS: Array[Vector3] = [Vector3(-10, 2.7, -6), Vector3(10, 2.7, 6), Vector3(-24, 2.7, 26)]
const BEACON_SPIN_S := 1.4
const AMBER := Color(1.0, 0.55, 0.1)

static func add(arena: GreyboxArena, half: float) -> Dictionary:
	var out := {"cargo": [], "vents": [], "beacons": []}
	for i in CRANE_X.size():
		var cargo := _hanging_cargo(arena, Vector3(CRANE_X[i] + CRANE_TROLLEY_OFFSET, 0, -half - 14.0), float(i) * 0.5)
		cargo.name = "HangingCargo%d" % i
		out["cargo"].append(cargo)
	out["ship"] = _ship(arena, -half - SHIP_Z_FROM_EDGE)
	for i in VENTS.size():
		var v := _vent(arena, VENTS[i])
		v.name = "SteamVent%d" % i
		out["vents"].append(v)
	for i in BEACONS.size():
		var b := _beacon(arena, BEACONS[i])
		b.name = "WarningBeacon%d" % i
		out["beacons"].append(b)
	Audio.play_ambience()
	return out

static func _unlit(color: Color, energy: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

static func _hanging_cargo(arena: GreyboxArena, at: Vector3, phase: float) -> Node3D:
	var root := Node3D.new()
	arena.add_child(root)
	root.position = at
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6.1, 2.6, 2.44)
	bm.material = HarborDressing.container_material(Color(0.12, 0.35, 0.55))
	box.mesh = bm
	root.add_child(box)
	var cable := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.08, 1.0, 0.08)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.1, 0.1, 0.1)
	cm.material = steel
	cable.mesh = cm
	root.add_child(cable)
	var set_y := func(y: float) -> void:
		box.position.y = y
		var len := CABLE_TOP - (y + 1.3)
		cable.scale.y = maxf(0.1, len)
		cable.position.y = y + 1.3 + len * 0.5
	set_y.call(CARGO_HIGH)
	var tw := root.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(phase * CARGO_PERIOD * 0.5)
	tw.tween_method(set_y, CARGO_HIGH, CARGO_LOW, CARGO_PERIOD * 0.5)
	tw.tween_method(set_y, CARGO_LOW, CARGO_HIGH, CARGO_PERIOD * 0.5)
	return root

static func _ship(arena: GreyboxArena, z: float) -> Node3D:
	var root := Node3D.new()
	root.name = "CargoShip"
	arena.add_child(root)
	var hull := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(130, 9, 22)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.06, 0.08)
	dark.roughness = 0.8
	hm.material = dark
	hull.mesh = hm
	hull.position.y = 2.0
	root.add_child(hull)
	var deck := MeshInstance3D.new()  # stacked containers on deck
	var dm := BoxMesh.new()
	dm.size = Vector3(90, 7, 18)
	dm.material = HarborDressing.container_material(Color(0.45, 0.2, 0.12))
	deck.mesh = dm
	deck.position = Vector3(-8, 10, 0)
	root.add_child(deck)
	var bridge := MeshInstance3D.new()
	var brm := BoxMesh.new()
	brm.size = Vector3(12, 14, 18)
	brm.material = dark
	bridge.mesh = brm
	bridge.position = Vector3(52, 13.5, 0)
	root.add_child(bridge)
	var windows := MeshInstance3D.new()  # a lit strip of bridge windows
	var wm := BoxMesh.new()
	wm.size = Vector3(12.2, 1.2, 18.2)
	wm.material = _unlit(Color(1.0, 0.85, 0.55), 2.0)
	windows.mesh = wm
	windows.position = Vector3(52, 18, 0)
	root.add_child(windows)
	for side in [-1.0, 1.0]:  # navigation lights: red port, green starboard
		var nav := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.8
		s.height = 1.6
		s.radial_segments = 8
		s.rings = 4
		s.material = _unlit(Color(1, 0.1, 0.05) if side < 0 else Color(0.1, 1, 0.3), 6.0)
		nav.mesh = s
		nav.position = Vector3(55, 21, side * 9.5)
		root.add_child(nav)
	var tw := root.create_tween().set_loops()
	tw.tween_property(root, "position", Vector3(SHIP_SPAN * 0.5, -1.0, z), SHIP_TIME).from(Vector3(-SHIP_SPAN * 0.5, -1.0, z))
	return root

static func _vent(arena: GreyboxArena, at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(6, int(18 * GraphicsSettings.current.particle_scale))
	p.lifetime = 4.0
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0.3, 0.2, 0)
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.6
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.85, 0.88, 0.95, 0.16)
	m.albedo_texture = _puff_texture()  # soft round puff, not a hard square
	m.disable_receive_shadows = true
	q.material = m
	p.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(p)
	p.position = at
	p.emitting = true
	return p

static var _puff: GradientTexture2D
static func _puff_texture() -> GradientTexture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_puff = GradientTexture2D.new()
		_puff.gradient = g
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.width = 64
		_puff.height = 64
	return _puff

## Amber warning beacon: a glowing housing with a spinning fan of light (no real light: cheap).
static func _beacon(arena: GreyboxArena, at: Vector3) -> Node3D:
	var root := Node3D.new()
	arena.add_child(root)
	root.position = at
	var housing := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.22
	cyl.height = 0.35
	cyl.radial_segments = 8
	cyl.material = _unlit(AMBER, 3.0)
	housing.mesh = cyl
	root.add_child(housing)
	var fan := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(6.0, 0.9)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var g := Gradient.new()
	g.set_color(0, Color(AMBER, 0.55))
	g.set_color(1, Color(AMBER, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 4
	fm.albedo_texture = gt
	q.material = fm
	fan.mesh = q
	fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fan)
	var tw := root.create_tween().set_loops()
	tw.tween_property(fan, "rotation:y", TAU, BEACON_SPIN_S).from(0.0)
	return root
