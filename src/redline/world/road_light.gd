class_name RoadLight
extends RefCounted
## Light baked along a REDLINE circuit without a single real lamp (docs/redline/CONTRACT.md budgets).
## `light`: what falls on the road, u = distance round the lap, v = across it (rgb = lamp pools and
## neon spill, a = how much sun and sky gets there: 0 in a tunnel). `mirror`: what stands beside the
## road, u = distance, v = height, left half and right half: a wet road reflects it.

const W := 2048
const H := 16
const MH := 32  ## rows per side
const MIRROR_TOP := 48.0  ## m of height the mirror strip covers

var length: float
var _l := PackedFloat32Array()
var _m := PackedFloat32Array()

func _init(p_length: float) -> void:
	length = p_length
	_l.resize(W * H * 4)
	_m.resize(W * MH * 2 * 4)
	for i in W * H:
		_l[i * 4 + 3] = 1.0

## Light that is everywhere (a glowing city sky).
func fill(c: Color) -> void:
	for i in W * H:
		_l[i * 4] += c.r
		_l[i * 4 + 1] += c.g
		_l[i * 4 + 2] += c.b

func _col(s: float) -> int:
	return posmod(int(floor(s / length * W)), W)

## A soft pool centred `s` m along and at `v` across (0 left edge .. 1 right edge).
func pool(s: float, v: float, reach: float, reach_v: float, c: Color) -> void:
	var px := length / W
	var n := int(ceil(reach / px))
	var at := int(round(s / px))
	for o in range(-n, n + 1):
		var fx := absf(o * px + at * px - s) / reach
		if fx >= 1.0:
			continue
		var col := posmod(at + o, W)
		for y in H:
			var fy := ((y + 0.5) / H - v) / reach_v
			var d := fx * fx + fy * fy
			if d >= 1.0:
				continue
			var k := (1.0 - d) * (1.0 - d)
			var i := (y * W + col) * 4
			_l[i] += c.r * k
			_l[i + 1] += c.g * k
			_l[i + 2] += c.b * k

## Something between the sun and the road: a soft dark spot (the shadow of a tree crown).
func dim(s: float, v: float, reach: float, reach_v: float, amount: float) -> void:
	var px := length / W
	var n := int(ceil(reach / px))
	var at_px := int(round(s / px))
	for y in H:
		var fy := ((y + 0.5) / H - v) / reach_v
		if absf(fy) >= 1.0:
			continue
		for o in range(-n, n + 1):
			var fx := o * px / reach
			var d := fx * fx + fy * fy
			if d < 1.0:
				var i := (y * W + posmod(at_px + o, W)) * 4 + 3
				_l[i] = maxf(0.5, _l[i] * (1.0 - amount * (1.0 - d)))

## Sun and sky reaching the road between two distances (1 = open, 0 = none), eased over `ease` m.
func shade(from: float, to: float, amount: float, ease_m: float = 8.0, v0: float = 0.0, v1: float = 1.0) -> void:
	var px := length / W
	var span := fposmod(to - from, length)
	for k in int(ceil((span + ease_m * 2.0) / px)):
		var o := k * px - ease_m
		var t := minf(smoothstep(-ease_m, ease_m * 0.2, o), 1.0 - smoothstep(span - ease_m * 0.2, span + ease_m, o))
		var col := _col(from + o)
		for y in range(int(v0 * H), int(ceil(v1 * H))):
			var i := (y * W + col) * 4 + 3
			_l[i] = minf(_l[i], lerpf(1.0, amount, t))

## Something bright beside the road: `side` -1 left, +1 right, from height h0 to h1.
func mirror(side: float, s0: float, s1: float, h0: float, h1: float, c: Color) -> void:
	var a := int(floor(s0 / length * W))
	var b := maxi(a, int(floor(s1 / length * W)))
	var y0 := clampi(int(h0 / MIRROR_TOP * MH), 0, MH - 1)
	var y1 := clampi(int(h1 / MIRROR_TOP * MH), y0, MH - 1)
	var base := MH if side > 0.0 else 0
	for x in range(a, b + 1):
		for y in range(y0, y1 + 1):
			var i := ((base + y) * W + posmod(x, W)) * 4
			_m[i] += c.r
			_m[i + 1] += c.g
			_m[i + 2] += c.b
			_m[i + 3] = 1.0

## The colour of the light at a point on the road (cars and effects may tint with it).
func at(s: float, v: float) -> Color:
	var i := (clampi(int(v * H), 0, H - 1) * W + _col(s)) * 4
	return Color(_l[i], _l[i + 1], _l[i + 2], _l[i + 3])

func light_texture() -> ImageTexture:
	return _texture(_l, H, false)

func mirror_texture() -> ImageTexture:
	return _texture(_m, MH * 2, true)

func _texture(data: PackedFloat32Array, h: int, mips: bool) -> ImageTexture:
	var img := Image.create_from_data(W, h, false, Image.FORMAT_RGBAF, data.to_byte_array())
	img.convert(Image.FORMAT_RGBAH)
	if mips:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
