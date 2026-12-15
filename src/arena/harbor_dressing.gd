class_name HarborDressing
extends RefCounted
## Turns the greybox layout into the rain-slick harbor yard (ART_DIRECTION.md) without changing any
## collision: wet-asphalt floor, container models on the container bodies, floodlight towers with
## sodium spotlights and fake light shafts, gantry cranes over the water, a skyline with blinking
## aviation lights, a reflection probe. Preset-dependent parts follow GraphicsSettings.

const CONTAINER := preload("res://assets/models/shipping_container.glb")
const TOWER := preload("res://assets/models/floodlight_tower.glb")
const CRANE := preload("res://assets/models/gantry_crane.glb")
const WET := preload("res://src/shaders/wet_asphalt.gdshader")
const WATER := preload("res://src/shaders/harbor_water.gdshader")
const ASPHALT := "res://assets/textures/asphalt_track/asphalt_track_1k_"
const METAL := "res://assets/textures/rusty_metal_02/rusty_metal_02_1k_"
const CONTAINER_PAINTS: Array[Color] = [Color(0.62, 0.16, 0.1), Color(0.1, 0.32, 0.55), Color(0.12, 0.42, 0.25),
	Color(0.75, 0.55, 0.12), Color(0.55, 0.56, 0.58), Color(0.55, 0.1, 0.3)]
const SODIUM := Color(1.0, 0.62, 0.25)
const AVIATION_RED := Color(1.0, 0.08, 0.03)

static func floor_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WET
	m.set_shader_parameter("albedo_tex", load(ASPHALT + "albedo.jpg"))
	m.set_shader_parameter("normal_tex", load(ASPHALT + "normal.jpg"))
	m.set_shader_parameter("rough_tex", load(ASPHALT + "roughness.jpg"))
	m.set_shader_parameter("ao_tex", load(ASPHALT + "ao.jpg"))
	var puddles := NoiseTexture2D.new()
	puddles.width = 256
	puddles.height = 256
	puddles.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	puddles.noise = fn
	m.set_shader_parameter("puddle_noise", puddles)
	var rip := NoiseTexture2D.new()
	rip.width = 128
	rip.height = 128
	rip.seamless = true
	rip.as_normal_map = true
	rip.bump_strength = 6.0
	var rn := FastNoiseLite.new()
	rn.frequency = 0.09
	rip.noise = rn
	m.set_shader_parameter("ripple_normal", rip)
	m.set_shader_parameter("wetness", 0.35)
	return m

## Steel loading ramp: dark worn metal with the rusty-metal detail maps.
static func ramp_material() -> StandardMaterial3D:
	var m := container_material(Color(0.22, 0.23, 0.25))
	m.metallic = 0.75
	m.uv1_scale = Vector3.ONE * 0.6
	return m

static func container_material(paint: Color) -> StandardMaterial3D:
	# Paint shows through (owner play-test: every box looked the same rusty orange); the metal maps
	# still give dents, grime and wear.
	var m := StandardMaterial3D.new()
	m.albedo_color = paint
	m.normal_enabled = true
	m.normal_texture = load(METAL + "normal.jpg")
	m.roughness_texture = load(METAL + "roughness.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = 0.5
	m.ao_enabled = true
	m.ao_texture = load(METAL + "ao.jpg")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.35
	return m

## Dress `arena` (a GreyboxArena after its layout was built). Returns nodes the arena toggles later.
static func dress(arena: GreyboxArena) -> Dictionary:
	var out := {"floodlights": [], "cones": [], "floor_mat": floor_material()}
	var floor_body := arena.get_node_or_null("Floor")
	if floor_body != null:
		for mi in floor_body.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = out["floor_mat"]
	var i := 0
	for body in arena.get_children():
		if body is StaticBody3D and str(body.name).begins_with("Container"):
			var mesh := body.find_child("*", false, false) as MeshInstance3D
			for c in body.get_children():
				if c is MeshInstance3D:
					(c as MeshInstance3D).visible = false
			var model: Node3D = CONTAINER.instantiate()
			model.position = Vector3(0, -1.3, 0)
			body.add_child(model)
			var mat := container_material(CONTAINER_PAINTS[i % CONTAINER_PAINTS.size()])
			for m2: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				for s in m2.mesh.get_surface_count():
					if m2.mesh.surface_get_name(s) == "steel":
						m2.set_surface_override_material(s, mat)
			i += 1
		elif body is StaticBody3D and str(body.name).begins_with("Ramp"):
			for c in body.get_children():
				if c is MeshInstance3D:
					(c as MeshInstance3D).material_override = ramp_material()
		elif body is StaticBody3D and str(body.name).begins_with("FloodPole"):
			for c in body.get_children():
				if c is MeshInstance3D:
					(c as MeshInstance3D).visible = false
	var half := arena.tiles * arena.tile_size * 0.5
	for corner: Vector3 in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		var base := corner * (half - 6.0)
		var tower: Node3D = TOWER.instantiate()
		tower.position = base
		tower.look_at_from_position(base, Vector3(0, 0, 0), Vector3.UP)
		arena.add_child(tower)
		var spot := SpotLight3D.new()
		spot.light_color = SODIUM
		spot.light_energy = 14.0
		spot.spot_range = 70.0
		spot.spot_angle = 48.0
		spot.spot_attenuation = 0.8
		arena.add_child(spot)
		spot.look_at_from_position(base + Vector3(0, 12.4, 0), base * 0.15, Vector3.UP)
		out["floodlights"].append(spot)
		var cone := _light_cone(spot)
		arena.add_child(cone)
		out["cones"].append(cone)
	_add_water_and_cranes(arena, half)
	out["life"] = HarborLife.add(arena, half)
	if not arena is RaceTrack:  # a race road carries its own paint
		out["markings"] = YardMarkings.add(arena)
	_add_skyline(arena, half)
	out["fog_cards"] = _add_fog_cards(arena, half)
	var probe := ReflectionProbe.new()
	probe.size = Vector3(half * 2.0, 24.0, half * 2.0)
	probe.position = Vector3(0, 6, 0)
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	arena.add_child(probe)
	out["probe"] = probe
	return out

## Low drifting mist sheets (camera-facing quads with a soft radial alpha) — the Mobile renderer
## has no volumetric fog. Toggled by the preset's fog_cards.
static func _add_fog_cards(arena: GreyboxArena, half: float) -> Array:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.75, 0.8, 0.9, 0.12))
	grad.set_color(1, Color(0.75, 0.8, 0.9, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_texture = tex
	mat.disable_receive_shadows = true
	# No proximity fade: on the Mobile renderer it forces a depth-texture copy every frame.
	# Fade out near the camera so driving through a card never washes out the screen.
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 6.0
	mat.distance_fade_max_distance = 18.0
	var cards: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 14:
		var mi := MeshInstance3D.new()
		mi.name = "FogCard"
		var q := QuadMesh.new()
		q.size = Vector2(rng.randf_range(14, 22), rng.randf_range(4, 6))
		q.material = mat
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(rng.randf_range(-half, half), rng.randf_range(0.6, 1.2), rng.randf_range(-half, half))  # ground mist
		arena.add_child(mi)
		cards.append(mi)
	return cards

## Fake volumetric shaft: an additive, unshaded cone under each floodlight (Mobile has no volumetrics).
static func _light_cone(spot: SpotLight3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "LightCone"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 5.0
	cyl.height = 13.0
	cyl.cap_top = false
	cyl.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.6, 0.3, 0.018)
	# Bright at the lamp, fading out towards the ground: reads as a shaft, not a solid cone.
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 4
	gt.height = 64
	mat.albedo_texture = gt
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 3.0
	mat.distance_fade_max_distance = 12.0
	mat.disable_receive_shadows = true
	cyl.material = mat
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = spot.transform
	mi.translate_object_local(Vector3(0, 0, -6.5))
	# Cylinder +Y (narrow top) -> towards the lamp: the shaft widens down to the ground.
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	return mi

static func _add_water_and_cranes(arena: GreyboxArena, half: float) -> void:
	var water := MeshInstance3D.new()
	water.name = "Water"
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 260)
	pm.subdivide_width = 40
	pm.subdivide_depth = 20
	var wm := ShaderMaterial.new()
	wm.shader = WATER
	var waves := NoiseTexture2D.new()
	waves.seamless = true
	waves.as_normal_map = true
	waves.bump_strength = 3.0
	waves.noise = FastNoiseLite.new()
	wm.set_shader_parameter("wave_normal", waves)
	pm.material = wm
	water.mesh = pm
	water.position = Vector3(0, -1.6, -half - 132.0)
	arena.add_child(water)
	# Quay edge + cranes standing on it, booms out over the water.
	ArenaBuilder.box(arena, Vector3(600, 3, 6), Transform3D(Basis(), Vector3(0, -1.5, -half - 4.0)), null, "Quay")
	for x in [-55.0, -18.0, 22.0, 60.0]:
		var crane: Node3D = CRANE.instantiate()
		crane.position = Vector3(x, 0, -half - 14.0)
		crane.rotation_degrees.y = 90.0
		arena.add_child(crane)

## A city skyline far across the water with blinking aviation lights. 1.0.7: the 22 buildings are
## ONE merged mesh and the lights three MultiMesh groups blinking out of phase (was 44 draws, now 4).
const SKYLINE_BUILDINGS := 22
const AVIATION_GROUPS := 3

static func _add_skyline(arena: GreyboxArena, half: float) -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.04, 0.05, 0.07)
	dark.roughness = 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7  # same skyline every time
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var groups: Array = []
	for g in AVIATION_GROUPS:
		groups.append([])
	for i in SKYLINE_BUILDINGS:
		var w := rng.randf_range(10, 28)
		var h := rng.randf_range(18, 70)
		var x := -230.0 + i * 21.0 + rng.randf_range(-4, 4)
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, 14)
		st.append_from(bm, 0, Transform3D(Basis(), Vector3(x, h * 0.5 - 2.0, -half - 250.0)))
		var phase := rng.randf()
		(groups[mini(int(phase * AVIATION_GROUPS), AVIATION_GROUPS - 1)] as Array).append(Vector3(x, h - 1.5, -half - 243.0))
	var sky := MeshInstance3D.new()
	sky.name = "HarborSkyline"
	sky.mesh = st.commit()
	sky.material_override = dark
	arena.add_child(sky)
	for g in AVIATION_GROUPS:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "AviationLights%d" % g
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = aviation_mesh()
		var pts: Array = groups[g]
		mm.instance_count = pts.size()
		for k in pts.size():
			mm.set_instance_transform(k, Transform3D(Basis(), pts[k]))
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.add_child(mmi)
		_blink(mmi, float(g) / AVIATION_GROUPS)

static var _aviation_mesh: SphereMesh
## One shared low-poly mesh + material for every blinker (they are tiny and far away).
static func aviation_mesh() -> SphereMesh:
	if _aviation_mesh == null:
		_aviation_mesh = SphereMesh.new()
		_aviation_mesh.radius = 0.6
		_aviation_mesh.height = 1.2
		_aviation_mesh.radial_segments = 8
		_aviation_mesh.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = AVIATION_RED
		mat.emission_enabled = true
		mat.emission = AVIATION_RED
		mat.emission_energy_multiplier = 6.0
		_aviation_mesh.material = mat
	return _aviation_mesh

static func _aviation_light(at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = aviation_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	return mi

static func _blink(mi: GeometryInstance3D, phase: float) -> void:
	var tw := mi.create_tween().set_loops()
	tw.tween_interval(phase * 1.5)
	tw.tween_property(mi, "visible", false, 0.0)
	tw.tween_interval(1.2)
	tw.tween_property(mi, "visible", true, 0.0)
	tw.tween_interval(0.3)
