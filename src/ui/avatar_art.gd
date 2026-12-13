class_name AvatarArt
extends RefCounted
## Preset profile pictures (original, drawn in code): a colour field with a bold emblem. Picked on the
## Profile page and shown on the menu chip. Stored on the device only (an index), never sent.

const COUNT := 12
const SIZE := 128
const EMBLEMS: PackedStringArray = ["wheel", "bolt", "flame", "star", "crown", "shield", "helmet",
	"diamond", "flag", "wrench", "heart", "turret"]
const COLORS: Array[Color] = [Color(0.95, 0.42, 0.08), Color(0.12, 0.55, 0.95), Color(0.85, 0.12, 0.25),
	Color(0.2, 0.75, 0.35), Color(0.65, 0.3, 0.9), Color(0.1, 0.75, 0.75), Color(0.95, 0.75, 0.1),
	Color(0.35, 0.38, 0.45), Color(0.9, 0.3, 0.6), Color(0.15, 0.25, 0.6), Color(0.55, 0.35, 0.2), Color(0.25, 0.5, 0.25)]

static var _cache: Dictionary = {}

static func make(index: int) -> ImageTexture:
	index = posmod(index, COUNT)
	if _cache.has(index):
		return _cache[index]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var base: Color = COLORS[index]
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x, y) / float(SIZE) * 2.0 - Vector2.ONE  # -1..1
			var r := p.length()
			if r > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var bg := base.lerp(base.darkened(0.55), clampf((p.y + 1.0) * 0.5, 0.0, 1.0))
			var ring := smoothstep(0.9, 0.93, r) * (1.0 - smoothstep(0.97, 1.0, r))
			var e := _emblem(EMBLEMS[index], p)
			var c := bg.lerp(Color(1, 1, 1), e * 0.95)
			c = c.lerp(Color(1, 1, 1, 1), ring * 0.6)
			c.a = 1.0 - smoothstep(0.98, 1.0, r)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_cache[index] = tex
	return tex

## Emblem coverage 0..1 at p (-1..1, y down).
static func _emblem(kind: String, p: Vector2) -> float:
	var q := Vector2(p.x, -p.y)  # y up
	match kind:
		"wheel":
			var r := q.length()
			var spokes := 1.0 - smoothstep(0.05, 0.09, absf(sin(atan2(q.y, q.x) * 3.0)) * r)
			return maxf(_band(r, 0.42, 0.58), spokes * step(r, 0.45) * step(0.12, r)) + step(r, 0.12)
		"bolt":
			return _poly(q, [Vector2(0.1, 0.62), Vector2(-0.32, 0.0), Vector2(-0.02, 0.0), Vector2(-0.14, -0.62), Vector2(0.32, 0.08), Vector2(0.02, 0.08)])
		"flame":  # teardrop: round base, licking tip
			var base_c := step((q - Vector2(0, -0.2)).length(), 0.34)
			var t := clampf((q.y + 0.2) / 0.85, 0.0, 1.0)
			var w := 0.34 * (1.0 - t) * (1.0 + 0.25 * sin(t * 7.0))
			var tip := step(-0.2, q.y) * step(q.y, 0.65) * step(absf(q.x - 0.08 * sin(t * 5.0)), w)
			return maxf(base_c, tip)
		"star":
			var a := atan2(q.y, q.x)
			var rr := 0.5 * (0.55 + 0.45 * cos(5.0 * (a - PI * 0.5)) * 0.5 + 0.22)
			return 1.0 - smoothstep(rr - 0.02, rr + 0.02, q.length())
		"crown":
			var inside := step(-0.35, q.y) * step(q.y, 0.05 + 0.3 * absf(sin((q.x + 0.5) * PI * 2.0))) * step(absf(q.x), 0.55)
			return inside
		"shield":
			return step(absf(q.x), 0.5 - maxf(0.0, -q.y) * 0.5) * step(q.y, 0.5) * step(-0.65, q.y)
		"helmet":
			var dome := step((q - Vector2(0, -0.05)).length(), 0.55) * step(-0.35, q.y)
			var visor := step(absf(q.y + 0.02), 0.1) * step(-0.05, q.x) * step(q.x, 0.55)
			return clampf(dome - visor, 0.0, 1.0)
		"diamond":
			return step(absf(q.x) + absf(q.y) * 0.75, 0.5)
		"flag":  # chequered flag on a pole
			var pole := step(absf(q.x + 0.42), 0.04) * step(absf(q.y), 0.6)
			var cloth := step(-0.38, q.x) * step(q.x, 0.48) * step(-0.05, q.y) * step(q.y, 0.55)
			var check := 1.0 if (int(floor((q.x + 0.38) / 0.172)) + int(floor((q.y + 0.05) / 0.2))) % 2 == 0 else 0.35
			return maxf(pole, cloth * check)
		"wrench":
			var d := absf(q.x * 0.707 + q.y * 0.707)
			var along := q.x * 0.707 - q.y * 0.707
			var shaft := step(d, 0.09) * step(absf(along), 0.45)
			var head := step((q - Vector2(-0.38, 0.38)).length(), 0.2) * (1.0 - step((q - Vector2(-0.45, 0.45)).length(), 0.1))
			return maxf(shaft, head)
		"heart":
			var h := Vector2(q.x, q.y * 1.2 - absf(q.x) * 0.55 + 0.1)
			return 1.0 - smoothstep(0.42, 0.45, h.length())
		"turret":
			var base_ := step(absf(q.x), 0.4) * step(absf(q.y + 0.25), 0.15)
			var dome := step((q - Vector2(0, -0.05)).length(), 0.25) * step(-0.1, q.y)
			var barrel := step(absf(q.y - 0.05), 0.05) * step(0.0, q.x) * step(q.x, 0.6)
			return maxf(maxf(base_, dome), barrel)
	return 0.0

## Shader-style step: 1 when x >= edge.
static func step(edge: float, x: float) -> float:
	return 1.0 if x >= edge else 0.0

static func _band(r: float, a: float, b: float) -> float:
	return step(a, r) * step(r, b)

## Point-in-polygon coverage (even-odd).
static func _poly(p: Vector2, pts: Array) -> float:
	var inside := false
	var j := pts.size() - 1
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[j]
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return 1.0 if inside else 0.0
