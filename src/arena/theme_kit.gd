class_name ThemeKit
extends RefCounted
## Shared helpers for the themed maps (0.8.2+). A theme re-skins the yard's fixed layout (floor,
## walls, cover boxes, ramps, corner pillars) and adds scenery, weather and wildlife around it.
## Presentation only: collision and spawn/bot data never change. Scenery is batched (MultiMesh) so a
## map costs a handful of draw calls on a phone.

const SURFACE := preload("res://src/shaders/surface.gdshader")
const TEX := "res://assets/textures/%s/%s_1k_"

const PROBE_HEIGHT := 24.0  ## m: reflection probe box height
const MIN_PARTICLES := 8
const SILK_ROUGH := 0.52  ## 2.2 (owner: "shiny and kinda weird"): nothing in a yard is glossier than satin …
const SILK_METAL := 0.3  ## … or more of a mirror than this
const SILK_SPECULAR := 0.3

## Ambient particle count for this device: the design count times the preset's particle_scale
## (LOW 0.5 … ULTRA 1.25), so mid-range phones aren't asked for flagship-level snow and ash.
static func particles(design_count: int) -> int:
	var sc := GraphicsSettings.current.particle_scale if GraphicsSettings.current != null else 1.0
	return maxi(MIN_PARTICLES, int(round(design_count * sc)))

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var out := {}
	if not theme.floor_texture.is_empty():
		var fm := pbr(theme.floor_texture, theme.floor_uv_scale, theme.floor_tint, theme.floor_roughness)
		for mi in meshes_of(arena, "Floor"):
			mi.material_override = fm
		out["floor_std"] = fm
	# One box-projected probe over the yard, rendered once: local reflections on paint and glossy floors.
	var half := arena.tiles * arena.tile_size * 0.5
	var probe := ReflectionProbe.new()
	probe.name = "ReflectionProbe"
	probe.size = Vector3(half * 2.0, PROBE_HEIGHT, half * 2.0)
	probe.position = Vector3(0, PROBE_HEIGHT * 0.25, 0)
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED  # shadows are lit by the sky, not by this (often dark) picture
	arena.add_child(probe)
	out["probe"] = probe
	var script: GDScript = load("res://src/arena/themes/%s.gd" % theme.id)
	var extra: Dictionary = script.call("dress", arena, theme)
	out.merge(extra, true)
	return out

## PBR material from a Poly Haven texture set (world-space triplanar, no UV seams on the boxes).
## What wear does to a scanned surface: [cracks, dirt at the foot]; the others show no cracks and get dirty.
const WEAR := {"concrete_block_wall": [1.0, 1.0], "castle_wall_slates": [0.7, 1.0], "asphalt_02": [1.0, 1.0], "dark_rock_02": [0.6, 0.6],
	"snow_02": [0.0, 0.0], "aerial_sand": [0.0, 0.0], "moon_dusted_01": [0.0, 0.5]}

static func pbr(slug: String, uv_scale: float, tint: Color = Color.WHITE, roughness: float = 1.0) -> ShaderMaterial:
	var p := TEX % [slug, slug]
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	var set_to := {&"albedo_tex": load(p + "albedo.jpg"), &"normal_tex": load(p + "normal.jpg"), &"orm_tex": load(p + "orm.jpg"),
		&"noise_tex": SurfaceValues.NOISE, &"tint": tint, &"roughness": roughness, &"specular": SILK_SPECULAR, &"uv_scale": uv_scale}
	for k: StringName in set_to:
		m.set_shader_parameter(k, set_to[k])
	if WEAR.has(slug):
		m.set_shader_parameter(&"cracked", WEAR[slug][0])
		m.set_shader_parameter(&"dirty", WEAR[slug][1])
	return m

static func flat(color: Color, roughness: float = 0.8, metallic: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = maxf(roughness, SILK_ROUGH)
	m.metallic = minf(metallic, SILK_METAL)
	m.metallic_specular = SILK_SPECULAR
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

## Layout bodies by name prefix (Container, Wall, Ramp, FloodPole, Floor).
static func bodies(arena: GreyboxArena, prefix: String) -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for c in arena.get_children():
		if c is StaticBody3D and str(c.name).begins_with(prefix):
			out.append(c)
	return out

static func meshes_of(arena: GreyboxArena, prefix: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for b in bodies(arena, prefix):
		for c in b.find_children("*", "MeshInstance3D", true, false):
			out.append(c as MeshInstance3D)
	return out

static func reskin(arena: GreyboxArena, prefix: String, mat: Material) -> void:
	for mi in meshes_of(arena, prefix):
		mi.material_override = mat

## Hide a body's greybox mesh (its collision stays) and return the box size for a replacement look.
static func hide_box(body: StaticBody3D) -> Vector3:
	for c in body.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false
	return box_size(body)

## The size of a body's collision box.
static func box_size(body: StaticBody3D) -> Vector3:
	for c in body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			return ((c as CollisionShape3D).shape as BoxShape3D).size
	return Vector3.ONE

## One MultiMesh of `mesh` at the given transforms (one draw call for a whole forest).
static func scatter(parent: Node3D, node_name: String, mesh: Mesh, xforms: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.set_meta("xforms", xforms)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # scenery: a shadow pass would draw it all again  # the headless renderer keeps no instance data; tests read this
	parent.add_child(mmi)
	return mmi

## Points on a ring around the yard (outside the walls), jittered. r_min is a square distance: the
## yard is square, so a point is pushed out until max(|x|, |z|) >= r_min (the corners included).
static func ring(count: int, r_min: float, r_max: float, rng: RandomNumberGenerator) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in count:
		var a := TAU * (float(i) + rng.randf() * 0.6) / float(count)
		var r := rng.randf_range(r_min, r_max)
		out.append(outside(Vector3(cos(a) * r, 0, sin(a) * r), r_min))
	return out

## Push a ground point straight out from the centre until it clears the square of half-size `clear`.
static func outside(p: Vector3, clear: float) -> Vector3:
	var m := maxf(absf(p.x), absf(p.z))
	if m >= clear or m <= 0.0:
		return p
	var q := p * (clear / m)
	q.y = p.y
	return q

## Merge primitives (with transforms) into one mesh per material (few draw calls per creature).
static func compose(parts: Array) -> ArrayMesh:
	var by_mat := {}
	for p: Array in parts:  # [PrimitiveMesh, Transform3D, Material]
		var key: Material = p[2]
		if not by_mat.has(key):
			by_mat[key] = MeshJoin.new()
		(by_mat[key] as MeshJoin).add(p[0], p[1])
	var mesh := ArrayMesh.new()
	for m: Material in by_mat:
		var st := SurfaceTool.new()
		st.create_from_arrays((by_mat[m] as MeshJoin).arrays())
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	return mesh

static func sphere(r: float, h: float = -1.0, seg: int = 10) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h if h > 0.0 else r * 2.0
	s.radial_segments = seg
	s.rings = maxi(3, seg / 2)
	return s

static func cone(r_bottom: float, r_top: float, h: float, seg: int = 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r_bottom
	c.top_radius = r_top
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot_deg * PI / 180.0) * Basis.from_scale(scale), pos)  # local scale (Basis.scaled would scale in world axes and shear)

## Something that circles a centre at a height, banking into the turn (birds, fish, sharks).
static func orbit(parent: Node3D, node: Node3D, centre: Vector3, radius: float, height: float, period: float,
		phase: float = 0.0, bob: float = 0.0) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = centre
	parent.add_child(pivot)
	pivot.add_child(node)
	node.position = Vector3(radius, height, 0)
	node.rotation_degrees.y = 0.0 if period > 0.0 else 180.0  # nose along the circle (+Y spin carries +X towards -Z)
	pivot.rotation.y = phase
	var tw := pivot.create_tween().set_loops()
	tw.tween_property(pivot, "rotation:y", phase + TAU * signf(period), absf(period)).from(phase)
	if bob > 0.0:
		var tb := node.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		tb.tween_property(node, "position:y", height + bob, absf(period) * 0.13)
		tb.tween_property(node, "position:y", height - bob, absf(period) * 0.13)
	return pivot

## Flap two wing nodes (birds) or sweep a tail (fish, sharks).
static func flap(node: Node3D, axis: String, amount_deg: float, period: float) -> void:
	var tw := node.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tw.tween_property(node, "rotation_degrees:" + axis, amount_deg, period * 0.5).from(-amount_deg)
	tw.tween_property(node, "rotation_degrees:" + axis, -amount_deg, period * 0.5)

## Sky material for maps without an HDRI (space, deep sea).
static func procedural_sky(theme: MapTheme) -> Material:
	var shader_path := "res://src/shaders/%s_sky.gdshader" % theme.sky_mode
	if ResourceLoader.exists(shader_path):
		var m := ShaderMaterial.new()
		m.shader = load(shader_path)
		return m
	var p := ProceduralSkyMaterial.new()
	p.sky_top_color = theme.fog_color.darkened(0.6)
	p.sky_horizon_color = theme.fog_color
	p.ground_bottom_color = theme.fog_color.darkened(0.8)
	return p

const WEATHER_DROP := 12.0  ## m it falls round the camera

## Restyle the yard's shared weather emitter (rain by default) for this map.
static func weather(arena: GreyboxArena, mesh_size: Vector2, color: Color, speed: float, spread: float,
		billboard: int = BaseMaterial3D.BILLBOARD_FIXED_Y) -> void:
	var r := arena._rain
	var q := QuadMesh.new()
	q.size = mesh_size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.billboard_mode = billboard
	m.albedo_texture = HarborLife._puff_texture() if billboard == BaseMaterial3D.BILLBOARD_ENABLED else null
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = GreyboxArena.RAIN_NEAR.x
	m.distance_fade_max_distance = GreyboxArena.RAIN_NEAR.y
	q.material = m
	r.mesh = q
	r.initial_velocity_min = speed * 0.85
	r.initial_velocity_max = speed * 1.15
	r.spread = spread
	r.lifetime = WEATHER_DROP / speed
