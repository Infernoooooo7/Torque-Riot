class_name CarLod
## 1.0.27 (owner: "optimize the game more"): the far level of detail of a car. Up close a car is ~25
## draws (paint, trim, carbon, chrome, glass, lamps, tyres, rims, calipers, discs... and its turret);
## past the preset's car_lod_distance (data/graphics_presets.tres) it is ONE merged mesh: every surface
## but the paint in one shared material (car_far.gdshader: per-vertex colour, roughness, metallic and
## glow) plus the paint, which keeps the car's own paint material: 2 draws. The turret gets its own
## (Turret.set_far_lod): 1 more. Built once per car model straight from the model file and shared by
## every car of that model; the model's import LODs carry over, merged level by level.
##
## KartVisual hangs every detailed part off the far mesh (Node3D.visibility_parent, Godot's HLOD): the
## renderer shows the parts only while the camera is closer than the far mesh's visibility_range_begin
## and the far mesh only beyond it, so the switch costs no script per frame and the two never both show.

const SHADER := preload("res://src/kart/car_far.gdshader")
const TRIM_SURFACE := 0  ## every surface but the paint, one shared material
const PAINT_SURFACE := 1  ## the paint: KartVisual puts the car's own paint material on it
const HYSTERESIS := 2.0  ## m: a car hovering at the switch distance doesn't flicker between the two
## Per-vertex flags (UV2.x), as in car_far.gdshader.
const PLATE_BITS := 3  ## hull plate 1 / 2: each hides on its own when it comes off
const PAINTED := 4  ## wears the paint colour (the hull plates)
const RIM := 8  ## Garage rim colour
const CALIPER := 16  ## Garage caliper colour
const TAIL := 32  ## tail lamp: glows with the car's tail-lamp energy (brighter while braking)
## LOD levels of a merged surface: at each edge length every source surface uses its coarsest import LOD
## within it, so the far mesh is never coarser than the detailed car would be at that distance.
const LOD_EDGES: Array[float] = [0.005, 0.01, 0.02, 0.04, 0.08, 0.16, 0.32, 0.64, 1.28]
const DEFAULT_ROUGHNESS := 0.5  ## a surface without a StandardMaterial3D
const TEXTURE_FALLBACK := Color(0.35, 0.33, 0.3)  ## mean of a texture that can't be read back (no decoder for its format)
const MEAN_MIP_PX := 8  ## a texture's mean colour comes from its mip of about this size
const GLOW_EPS := 0.001

static var _material: ShaderMaterial
static var _paint_placeholder: StandardMaterial3D
static var _bodies: Dictionary = {}  ## roster index -> ArrayMesh
static var _means: Dictionary = {}  ## Texture2D -> Color

## The one material every far mesh shares (per-car colours are instance uniforms).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.resource_name = "car_far"
		_material.shader = SHADER
	return _material

const BAKED := "res://assets/models/cars/far/%s.res"  ## by tools/models/bake_far.gd

static func baked_path(car: int) -> String:
	return BAKED % Prefs.GARAGE.CARS.ids[car]

## The far mesh of roster car `car`: [TRIM_SURFACE, PAINT_SURFACE], shared. Baked (2.13.1): building it here
## meant reading every surface of the car back from the graphics chip as a match opened.
static func body_mesh(car: int) -> ArrayMesh:
	if not _bodies.has(car):
		_bodies[car] = dressed(load(baked_path(car)) as ArrayMesh)
	return _bodies[car]

## A baked far mesh carries no materials: they are shared, and the car's own.
static func dressed(m: ArrayMesh) -> ArrayMesh:
	m.surface_set_material(TRIM_SURFACE, material())
	if m.get_surface_count() > PAINT_SURFACE:
		m.surface_set_material(PAINT_SURFACE, paint_placeholder())
	return m

## The bake.
static func build_body(car: int) -> ArrayMesh:
	var roster := Prefs.GARAGE.CARS
	var root := (load(roster.models[car]) as PackedScene).instantiate() as Node3D
	var tint := KartVisual.paint_tint(car)
	var b := Builder.new()
	var plate := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var xf := relative_transform(mi, root)
		var bits := 0
		if mi.name.begins_with("HullPlate"):  # the same order as KartVisual._plates
			bits = (1 << plate) & PLATE_BITS
			plate += 1
		for s in mi.mesh.get_surface_count():
			var own := mi.mesh.surface_get_material(s)
			var kind := KartVisual.surface_kind(mi.mesh.surface_get_name(s))
			match kind:
				"paint":
					b.add(mi.mesh, s, xf, own, bits, PAINT_SURFACE)
				"plate":
					b.add(mi.mesh, s, xf, own, bits | PAINTED, TRIM_SURFACE, tint)
				"taillight":
					b.add(mi.mesh, s, xf, KartVisual.taillight_material(), bits | TAIL)
				"rim":
					b.add(mi.mesh, s, xf, own, bits | RIM)
				"caliper":
					b.add(mi.mesh, s, xf, own, bits | CALIPER)
				_:
					b.add(mi.mesh, s, xf, _flat_look(kind, own), bits)
	root.free()
	var m := b.commit()
	m.resource_name = "%s_far" % roster.ids[car]
	return m

## How a surface looks up close (KartVisual._load_body): the shared car material, unless that one is
## textured (tyre tread, drilled disc): then the model's own material in the texture's mean colour stands in.
static func _flat_look(kind: String, own: Material) -> Material:
	var shared := CarMaterials.for_surface(kind) as BaseMaterial3D
	if shared != null and shared.albedo_texture == null:
		return shared
	if shared != null and own is BaseMaterial3D:
		var flat := own.duplicate() as BaseMaterial3D
		flat.albedo_color = texture_mean(shared.albedo_texture) * shared.albedo_color
		return flat
	return own

## `n`'s transform in `root`'s space (works outside the scene tree).
static func relative_transform(n: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != root and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## Mean colour of a texture, from a small mip (no full decompress); TEXTURE_FALLBACK if it can't be
## read back (a compressed format without a decoder on this platform). Cached per texture.
static func texture_mean(tex: Texture2D) -> Color:
	if tex == null:
		return Color.WHITE
	if _means.has(tex):
		return _means[tex]
	var mean := TEXTURE_FALLBACK
	var img := tex.get_image()
	if img != null and not img.is_empty():
		var small := _small_mip(img)
		if small.is_compressed():
			small.decompress()
		if not small.is_compressed() and not small.is_empty():
			var sum := Color(0, 0, 0, 0)
			for y in small.get_height():
				for x in small.get_width():
					sum += small.get_pixel(x, y)
			mean = sum / float(small.get_width() * small.get_height())
	_means[tex] = mean
	return mean

static func _small_mip(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var level := 0
	while level < img.get_mipmap_count() and maxi(w >> (level + 1), h >> (level + 1)) >= MEAN_MIP_PX:
		level += 1
	if level == 0:
		return img
	var data := img.get_data()
	var end := img.get_mipmap_offset(level + 1) if level < img.get_mipmap_count() else data.size()
	return Image.create_from_data(maxi(1, w >> level), maxi(1, h >> level), false, img.get_format(), data.slice(img.get_mipmap_offset(level), end))

## [albedo (sRGB), roughness, metallic, glow] of a material, flattened (textures -> their mean).
## `unit_glow`: leave the emission energy out (the tail lamps get theirs per car, as an instance uniform).
static func flat_surface(look: Material, unit_glow: bool = false) -> Array:
	var m := look as BaseMaterial3D
	if m == null:
		return [TEXTURE_FALLBACK, DEFAULT_ROUGHNESS, 0.0, 0.0]
	var albedo := m.albedo_color
	if m.albedo_texture != null:
		albedo *= texture_mean(m.albedo_texture)
	var roughness := m.roughness
	var metallic := m.metallic
	if m is ORMMaterial3D and m.orm_texture != null:
		var orm := texture_mean(m.orm_texture)
		roughness = orm.g
		metallic = orm.b
	if m.roughness_texture != null:
		roughness *= _channel(texture_mean(m.roughness_texture), m.roughness_texture_channel)
	if m.metallic_texture != null:
		metallic *= _channel(texture_mean(m.metallic_texture), m.metallic_texture_channel)
	var glow := 0.0
	if m.emission_enabled:
		var e := m.emission.srgb_to_linear() * (1.0 if unit_glow else m.emission_energy_multiplier)
		glow = e.get_luminance() / maxf(albedo.srgb_to_linear().get_luminance(), GLOW_EPS)
	return [albedo, roughness, metallic, glow]

static func _channel(c: Color, ch: BaseMaterial3D.TextureChannel) -> float:
	match ch:
		BaseMaterial3D.TEXTURE_CHANNEL_RED:
			return c.r
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
			return c.g
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE:
			return c.b
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA:
			return c.a
	return c.get_luminance()

## A surface's import LODs: [[edge length, PackedInt32Array]], finest first.
static func surface_lods(mesh: Mesh, s: int) -> Array:
	var out := []
	var d: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), s)
	var count := int(d.get("index_count", 0))
	var data: PackedByteArray = d.get("index_data", PackedByteArray())
	if count <= 0 or data.is_empty():
		return out
	var wide := data.size() / count >= 4
	for l: Dictionary in d.get("lods", []):
		out.append([float(l["edge_length"]), _decode_indices(l["index_data"], wide)])
	return out

static func _decode_indices(data: PackedByteArray, wide: bool) -> PackedInt32Array:
	if wide:
		return data.to_int32_array()
	var out := PackedInt32Array()
	out.resize(data.size() / 2)
	for i in out.size():
		out[i] = data.decode_u16(i * 2)
	return out

static func _offset(idx: PackedInt32Array, base: int, flip: bool) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(idx.size())
	for i in idx.size():
		out[i] = idx[i] + base
	if flip:  # mirrored node: keep the triangles facing out
		for t in range(0, out.size() - 2, 3):
			var k := out[t + 1]
			out[t + 1] = out[t + 2]
			out[t + 2] = k
	return out

## Gathers source surfaces into the far mesh's two surfaces (trim, paint) and commits them once.
class Builder:
	var _verts: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var _normals: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var _colors := PackedColorArray()  ## trim: albedo (sRGB, in the model's own shade) + roughness
	var _shades := PackedColorArray()  ## paint: the model's own shade (tools/models/bake_shade.gd)
	var _uvs := PackedVector2Array()  ## trim: metallic, glow
	var _flags := PackedVector2Array()  ## trim: flags, 0
	var _sources: Array[Array] = [[], []]  ## per surface: [LOD0 indices, [[edge, indices]...]] per source

	## Surface `s` of `mesh`, placed by `xf`, looking like `look` (paint: looks come from the car).
	func add(mesh: Mesh, s: int, xf: Transform3D, look: Material, flags: int = 0, target: int = TRIM_SURFACE, tint: Color = Color.WHITE) -> void:
		var arr := mesh.surface_get_arrays(s)
		var lods := CarLod.surface_lods(mesh, s)
		var scale := xf.basis.get_scale()
		var grow := maxf(absf(scale.x), maxf(absf(scale.y), absf(scale.z)))
		for l: Array in lods:
			l[0] = float(l[0]) * grow
		add_arrays(arr, lods, xf, look, flags, target, tint)

	## A stand-in box over `aabb` (scanned props: a few pixels far away, thousands of triangles up close).
	func add_box(aabb: AABB, xf: Transform3D, look: Material) -> void:
		var box := BoxMesh.new()
		box.size = aabb.size
		add_arrays(box.surface_get_arrays(0), [], xf * Transform3D(Basis.IDENTITY, aabb.get_center()), look, 0, TRIM_SURFACE)

	func add_arrays(arr: Array, lods: Array, xf: Transform3D, look: Material, flags: int, target: int, tint: Color = Color.WHITE) -> void:
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: Variant = arr[Mesh.ARRAY_NORMAL]
		var count := v.size()
		var base := _verts[target].size()
		_verts[target].append_array(xf * v)
		if n == null or (n as PackedVector3Array).size() != count:
			var up := PackedVector3Array()
			up.resize(count)
			up.fill(Vector3.UP)
			n = up
		var nx := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		var normals: PackedVector3Array = nx * (n as PackedVector3Array)
		if not xf.basis.is_conformal() or not is_equal_approx(absf(xf.basis.determinant()), 1.0):
			for i in normals.size():
				normals[i] = normals[i].normalized()
		_normals[target].append_array(normals)
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		var lod0 := PackedInt32Array()
		if idx == null or (idx as PackedInt32Array).is_empty():
			lod0.resize(count)
			for i in count:
				lod0[i] = i
		else:
			lod0 = idx
		var flip := xf.basis.determinant() < 0.0
		var levels := []
		for l: Array in lods:
			levels.append([float(l[0]), CarLod._offset(l[1], base, flip)])
		_sources[target].append([CarLod._offset(lod0, base, flip), levels])
		var shade := PackedColorArray()
		if arr[Mesh.ARRAY_COLOR] != null:
			shade = arr[Mesh.ARRAY_COLOR]
		else:
			shade.resize(count)
			shade.fill(Color.WHITE)
		if target != TRIM_SURFACE:
			_shades.append_array(shade)
			return
		var f := CarLod.flat_surface(look, (flags & TAIL) != 0)
		var albedo: Color = f[0] * tint
		var c := PackedColorArray()
		c.resize(count)
		for i in count:
			var one := (albedo.srgb_to_linear() * shade[i]).linear_to_srgb()
			c[i] = Color(one.r, one.g, one.b, float(f[1]))
		_colors.append_array(c)
		var u := PackedVector2Array()
		u.resize(count)
		u.fill(Vector2(float(f[2]), float(f[3])))
		_uvs.append_array(u)
		var fl := PackedVector2Array()
		fl.resize(count)
		fl.fill(Vector2(float(flags), 0.0))
		_flags.append_array(fl)

	## The mesh: TRIM_SURFACE (shared far material), then PAINT_SURFACE if anything was painted.
	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for t in [TRIM_SURFACE, PAINT_SURFACE]:
			if _sources[t].is_empty():
				continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = _verts[t]
			arr[Mesh.ARRAY_NORMAL] = _normals[t]
			if t == TRIM_SURFACE:
				arr[Mesh.ARRAY_COLOR] = _colors
				arr[Mesh.ARRAY_TEX_UV] = _uvs
				arr[Mesh.ARRAY_TEX_UV2] = _flags
			else:
				arr[Mesh.ARRAY_COLOR] = _shades
			var lod0 := PackedInt32Array()
			for src: Array in _sources[t]:
				lod0.append_array(src[0])
			arr[Mesh.ARRAY_INDEX] = lod0
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], _merged_lods(_sources[t], lod0.size()))
			var i := mesh.get_surface_count() - 1
			mesh.surface_set_name(i, "far_trim" if t == TRIM_SURFACE else "far_paint")
			mesh.surface_set_material(i, CarLod.material() if t == TRIM_SURFACE else CarLod.paint_placeholder())
		return mesh

	## {edge length: indices}: per LOD_EDGES level, every source at its coarsest LOD within it.
	func _merged_lods(sources: Array, full: int) -> Dictionary:
		var out := {}
		var last := full
		for e: float in LOD_EDGES:
			var merged := PackedInt32Array()
			for src: Array in sources:
				var pick: PackedInt32Array = src[0]
				for l: Array in src[1]:
					if float(l[0]) <= e:
						pick = l[1]
				merged.append_array(pick)
			if merged.size() < last:
				out[e] = merged
				last = merged.size()
		return out

## What the far paint surface wears until KartVisual puts the car's paint on it.
static func paint_placeholder() -> StandardMaterial3D:
	if _paint_placeholder == null:
		_paint_placeholder = StandardMaterial3D.new()
		_paint_placeholder.resource_name = "far_paint"
		_paint_placeholder.albedo_color = KartVisual.BODY_COLOR
		_paint_placeholder.vertex_color_use_as_albedo = true
	return _paint_placeholder
