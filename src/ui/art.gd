class_name MenuArt
extends RefCounted
## Pictures for the menus (2.0.1): photographs of real matches, taken by tools/screenshot/key_art.gd.

const DIR := "res://assets/ui/art/"

static func pic(id: String) -> Texture2D:
	var path := DIR + id + ".webp"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

static func map(id: String) -> Texture2D:
	return pic("map_" + id)

## Texture coordinates (0..1) that make a picture cover a box without stretching it; `zoom` >= 1
## moves closer to `focus`.
static func cover_uv(tex: Vector2, box: Vector2, zoom: float = 1.0, focus: Vector2 = Vector2(0.5, 0.5)) -> Rect2:
	var k := maxf(box.x / tex.x, box.y / tex.y) * zoom
	var s := Vector2(box.x / (tex.x * k), box.y / (tex.y * k))
	return Rect2((Vector2.ONE - s) * focus, s)

## Draw a picture over `shape` (points inside `box`), covering it.
static func draw(on: CanvasItem, tex: Texture2D, shape: PackedVector2Array, box: Rect2, tint: Color, zoom: float = 1.0, focus: Vector2 = Vector2(0.5, 0.5)) -> void:
	if tex == null:
		on.draw_colored_polygon(shape, Color("1a1f2b"))
		return
	var r := cover_uv(tex.get_size(), box.size, zoom, focus)
	var uv := PackedVector2Array()
	for p in shape:
		uv.append(r.position + (p - box.position) / box.size * r.size)
	on.draw_colored_polygon(shape, tint, uv, tex)
