class_name RedlineFxArt
## The show's small generated textures and meshes, built once and shared (no files).

const PUFF_PX := 64
const NOISE_PX := 128

static var _puff: ImageTexture
static var _noise: ImageTexture
static var _meshes: Dictionary = {}

## A soft, lumpy puff (alpha only matters).
static func puff() -> ImageTexture:
	if _puff == null:
		var n := FastNoiseLite.new()
		n.seed = 4
		n.frequency = 0.06
		n.fractal_octaves = 3
		var img := Image.create_empty(PUFF_PX, PUFF_PX, false, Image.FORMAT_RGBA8)
		for y in PUFF_PX:
			for x in PUFF_PX:
				var r := Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * PUFF_PX * 0.5) / (PUFF_PX * 0.5)
				var lump := n.get_noise_2d(x, y) * 0.55
				var a := smoothstep(1.0, 0.15, r + lump * (0.4 + r * 0.6))
				img.set_pixel(x, y, Color(1, 1, 1, a * smoothstep(1.0, 0.85, r)))
		img.generate_mipmaps()
		_puff = ImageTexture.create_from_image(img)
	return _puff

static func noise() -> ImageTexture:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 9
		n.frequency = 0.035
		n.fractal_octaves = 3
		var img := n.get_seamless_image(NOISE_PX, NOISE_PX)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise

## Three cards crossed along +Z, 1 m long, UV.y from tip (0) to end (1), and the tip's own glow.
static func flame(width: float) -> ArrayMesh:
	var key := "flame%.2f" % width
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI * k / 3.0
		var side := Vector3(cos(a), sin(a), 0.0) * width * 0.5
		st.set_normal(Vector3(-sin(a), cos(a), 0.0))
		st.set_uv2(Vector2.ZERO)
		_quad(st, -side, side, -side + Vector3(0, 0, 1), side + Vector3(0, 0, 1))
	st.set_normal(Vector3.BACK)
	st.set_uv2(Vector2.ONE)  # a glow at the tip that always faces the camera
	_quad(st, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	_meshes[key] = st.commit()
	return _meshes[key]

## A flat unit square on the ground.
static func floor_quad() -> ArrayMesh:
	if not _meshes.has("floor"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_quad(st, Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5))
		_meshes["floor"] = st.commit()
	return _meshes["floor"]

## A flat grid with nothing but UVs that matter: the beam's shader places it.
static func strip(across: int, along: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in along:
		for x in across:
			for p: Array in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var uv := Vector2(float(x + int(p[0])) / across, float(y + int(p[1])) / along)
				st.set_uv(uv)
				st.add_vertex(Vector3(uv.x - 0.5, 0.0, -uv.y))
	return st.commit()

## Two ribbons `half` m either side of the middle, `segments` long; the shader stretches and bends them.
static func trail(half: float, width: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var c := side * half
		for i in segments:
			var v0 := float(i) / segments
			var v1 := float(i + 1) / segments
			for p: Array in [[-0.5, v0], [0.5, v0], [-0.5, v1], [-0.5, v1], [0.5, v0], [0.5, v1]]:
				st.set_uv(Vector2(float(p[0]) + 0.5, p[1]))
				st.add_vertex(Vector3(c + float(p[0]) * width, 0.0, 0.0))
	return st.commit()

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Array in [[a, 0, 0], [b, 1, 0], [c, 0, 1], [c, 0, 1], [b, 1, 0], [d, 1, 1]]:
		st.set_uv(Vector2(p[1], p[2]))
		st.add_vertex(p[0])
