class_name LookDev
extends RefCounted
## Realism stage 2 (0.14.1): the per-map "look" — a colour grade baked into a small 3D LUT (split tone
## shadows/highlights, contrast around mid-grey, saturation) and a lens-dirt texture for the glow.
## Both are generated in code (no assets) and cost nothing extra: the tonemap pass already runs.

const LUT_SIZE := 16
const DIRT_SIZE := 256
const DIRT_SPOTS := 70
const DIRT_SEED := 4421

## `theme` null: no grade, only the film curve's lifted toe (`toe`, data/film_tone.tres).
static func grading_lut(theme: MapTheme, toe: float = 0.0) -> ImageTexture3D:
	var n := float(LUT_SIZE - 1)
	var slices: Array[Image] = []
	for b in LUT_SIZE:
		var img := Image.create(LUT_SIZE, LUT_SIZE, false, Image.FORMAT_RGB8)
		for g in LUT_SIZE:
			for r in LUT_SIZE:
				var c := Color(lift(r / n, toe), lift(g / n, toe), lift(b / n, toe))
				img.set_pixel(r, g, grade(c, theme) if theme != null else c)
		slices.append(img)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGB8, LUT_SIZE, LUT_SIZE, LUT_SIZE, false, slices)
	return tex

const TOE_END := 0.4  ## of the picture's range: brighter than this stays as it is

## Dark greys raised by up to `toe`; black stays black.
static func lift(v: float, toe: float) -> float:
	var x := minf(v / TOE_END, 1.0)
	return v + toe * 4.0 * x * (1.0 - x)

## One colour through the map's grade.
static func grade(c: Color, theme: MapTheme) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	var tint := Color.WHITE.lerp(theme.grade_shadows, (1.0 - l) * (1.0 - l)) * Color.WHITE.lerp(theme.grade_highlights, l * l)
	var out := Color(c.r * tint.r, c.g * tint.g, c.b * tint.b)
	out = Color(_contrast(out.r, theme.grade_contrast), _contrast(out.g, theme.grade_contrast), _contrast(out.b, theme.grade_contrast))
	var l2 := out.r * 0.2126 + out.g * 0.7152 + out.b * 0.0722
	out = Color(l2, l2, l2).lerp(out, theme.grade_saturation)
	return Color(clampf(out.r, 0, 1), clampf(out.g, 0, 1), clampf(out.b, 0, 1))

static func _contrast(v: float, k: float) -> float:
	return (v - 0.5) * k + 0.5

## Soft smudges and specks, brightest towards the edges, multiplied into the bloom (a dirty lens).
static var _dirt: ImageTexture
static func lens_dirt() -> ImageTexture:
	if _dirt != null:
		return _dirt
	var img := Image.create(DIRT_SIZE, DIRT_SIZE, false, Image.FORMAT_RGB8)
	img.fill(Color(0.08, 0.08, 0.08))
	var rng := RandomNumberGenerator.new()
	rng.seed = DIRT_SEED
	for i in DIRT_SPOTS:
		var cx := rng.randf() * DIRT_SIZE
		var cy := rng.randf() * DIRT_SIZE
		var rad := rng.randf_range(3.0, 22.0)
		var k := rng.randf_range(0.25, 0.8)
		for y in range(maxi(0, int(cy - rad)), mini(DIRT_SIZE, int(cy + rad))):
			for x in range(maxi(0, int(cx - rad)), mini(DIRT_SIZE, int(cx + rad))):
				var d := Vector2(x - cx, y - cy).length() / rad
				if d < 1.0:
					var c := img.get_pixel(x, y)
					var add := (1.0 - d * d) * k
					img.set_pixel(x, y, Color(minf(1.0, c.r + add), minf(1.0, c.g + add), minf(1.0, c.b + add * 0.95)))
	_dirt = ImageTexture.create_from_image(img)
	return _dirt
