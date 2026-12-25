extends Node
## Finds the patches of sun between two shades on every baked lap and writes data/redline/sun_beams.tres.
## Run after tools/gfx/bake_sun.tscn: $GODOT --headless --path . res://tools/gfx/find_beams.tscn

const ROW := 8  ## of 16 across the road: the middle
const LIT := 0.5
const PATCH := Vector2(4.0, 40.0)  ## m of light
const SHADE := 6.0  ## m of shade on either side
const APART := 34.0  ## m from one shaft to the next
const MOST := 26  ## a lap

func _ready() -> void:
	var out := SunBeams.new()
	for def in Redline.tracks():
		if not ResourceLoader.exists("res://data/redline/worlds/%s.tres" % def.environment):
			continue
		var path := TrackPath.new(def)
		for hour: String in RedlineTime.ids():
			var file := SunShadow.baked_path(def.environment, hour)
			var look := RedlineTime.apply(load("res://data/redline/worlds/%s.tres" % def.environment), hour)
			if look.night or not FileAccess.file_exists(file):
				continue
			var img := Image.new()
			img.load_png_from_buffer(FileAccess.get_file_as_bytes(file))
			var spots := _spots(img, def, path.length)
			if not spots.is_empty():
				out.spots["%s_%s" % [def.environment, hour]] = PackedVector2Array(spots)
			print("%-16s %-7s %d" % [def.environment, hour, spots.size()])
	ResourceSaver.save(out, "res://data/redline/sun_beams.tres")
	get_tree().quit()

func _spots(img: Image, def: RedlineTrackDef, length: float) -> Array[Vector2]:
	var n := img.get_width()
	var m := length / n
	var lit := PackedByteArray()
	for x in n:
		lit.append(int(img.get_pixel(x, ROW).r > LIT))
	var out: Array[Vector2] = []
	var x := 0
	var last := -INF
	while x < n:
		if lit[x] == 1 and lit[posmod(x - 1, n)] == 0:
			var e := x
			while e < x + n and lit[e % n] == 1:
				e += 1
			var long := (e - x) * m
			if long >= PATCH.x and long <= PATCH.y and x * m - last > APART and _dark(lit, x - 1, -1, m) >= SHADE and _dark(lit, e, 1, m) >= SHADE \
					and not _covered(def, x * m, length) and not _covered(def, e * m, length):
				out.append(Vector2(float(x) / n, float(e) / n))
				last = x * m
			x = e
		x += 1
	while out.size() > MOST:  # every other one, until few enough are left
		for k in range(out.size() - 2, 0, -2):
			if out.size() > MOST:
				out.remove_at(k)
	return out

func _dark(lit: PackedByteArray, from: int, way: int, m: float) -> float:
	var k := 0
	while k * m < SHADE * 2.0 and lit[posmod(from + k * way, lit.size())] == 0:
		k += 1
	return k * m

func _covered(def: RedlineTrackDef, s: float, length: float) -> bool:
	for q in def.set_pieces:
		if str(q["kind"]) in ["tunnel", "gallery"] and fposmod(s - float(q["from"]) + 12.0, length) <= fposmod(float(q["to"]) - float(q["from"]), length) + 24.0:
			return true
	return false
