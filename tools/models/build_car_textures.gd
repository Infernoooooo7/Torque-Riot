extends SceneTree
## Realism stage 3 (0.14.2): the road cars' shared detail maps, drawn by code (license "original"):
##   tyre_albedo/tyre_normal  u = around the tyre, v = across the lathed profile (bead → bead):
##     sidewalls with a rim-protector ring, shoulders, a directional tread with two circumferential
##     grooves (tools/models/build_cars.gd sets v per profile point to match TYRE_* below)
##   disc_albedo/disc_normal  planar: a cross-drilled, slotted ventilated disc with a dark hat
##   tyre_orm, disc_orm       red = occlusion, green = roughness, blue = metal (graphics brief 2)
##   flake_normal             metallic flake under the clear coat (tiles; projected triplanar)
## Run: godot --headless --path . --script res://tools/models/build_car_textures.gd, then
## python3 tools/fix_texture_imports.py and $GODOT --headless --path . --import

const OUT := "res://assets/textures/cars/"
const TYRE_W := 2048
const TYRE_H := 512
const TYRE_BLOCKS := 40  ## tread blocks around the tyre
const TREAD := Vector2(0.36, 0.64)  ## v range of the tread face
const SHOULDER := 0.07  ## v width of each shoulder outside the tread
const GROOVES := [0.44, 0.56]  ## circumferential grooves
const GROOVE_HALF := 0.018
const DISC := 1024
const DISC_HAT := 0.6  ## radius (of the texture's half size) where the braking surface starts
const FLAKE := 256

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_tyre()
	_disc()
	_flake()
	quit()

func _save(img: Image, name: String) -> void:
	var err := img.save_png(OUT + name)
	print("TEX %s (%s)" % [name, error_string(err)])

## Tread height 0..1 (1 = rubber surface, 0 = bottom of a groove).
func _tyre_height(u: float, v: float) -> float:
	var c := absf(v - 0.5)
	if v > TREAD.x - SHOULDER and v < TREAD.y + SHOULDER:
		for g: float in GROOVES:
			if absf(v - g) < GROOVE_HALF:
				return 0.0
		var on_tread := v >= TREAD.x and v <= TREAD.y
		var slant := fposmod(u * TYRE_BLOCKS + c * 6.0, 1.0)  # directional V-pattern
		if c > GROOVES[1] - 0.5 + GROOVE_HALF and slant < (0.12 if on_tread else 0.2):
			return 0.15
		if c < GROOVES[1] - 0.5 - GROOVE_HALF and fposmod(u * TYRE_BLOCKS * 2.0, 1.0) < 0.05:
			return 0.55  # sipes in the centre rib
		return 1.0 if on_tread else 0.85
	# sidewall: flat, one raised rim-protector ring and a fine moulding line
	var d := minf(v, 1.0 - v)
	if absf(d - 0.1) < 0.018:
		return 0.9
	if absf(d - 0.22) < 0.004:
		return 0.62
	return 0.55

func _tyre() -> void:
	var h := Image.create(TYRE_W, TYRE_H, false, Image.FORMAT_RGB8)
	var a := Image.create(TYRE_W, TYRE_H, false, Image.FORMAT_RGB8)
	var o := Image.create(TYRE_W, TYRE_H, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1402
	for y in TYRE_H:
		var v := (y + 0.5) / TYRE_H
		for x in TYRE_W:
			var u := (x + 0.5) / TYRE_W
			var t := _tyre_height(u, v)
			h.set_pixel(x, y, Color(t, t, t))
			var on_tread := v >= TREAD.x and v <= TREAD.y
			# Rubber reflects 3-5 % of the light (2.14; it was 0.3 %, too black to show the tread at all).
			var base := 0.235 if on_tread else 0.28  # the satin wall lies at 0.55 of the height: about 0.19, a touch darker than the tread
			var g := lerpf(0.07, base, clampf(t, 0.0, 1.0)) + rng.randf_range(-0.012, 0.012)
			a.set_pixel(x, y, Color(g, g, g * 1.04))
			# worn tread and dusty grooves are the roughest, the moulded wall a little smoother
			var rough := (0.93 if on_tread else 0.86) + (0.05 if t < 0.2 else 0.0) + rng.randf_range(-0.02, 0.02)
			o.set_pixel(x, y, Color(lerpf(0.4, 1.0, smoothstep(0.0, 0.5, t)), rough, 0.0))
	_save(a, "tyre_albedo.png")
	_save(o, "tyre_orm.png")
	h.bump_map_to_normal_map(12.0)
	_save(h, "tyre_normal.png")

func _disc_height(px: float, py: float) -> float:
	var p := Vector2(px, py)
	var r := p.length()
	if r > 1.0:
		return 0.6
	if r < DISC_HAT:
		return 0.85 if r > 0.22 else 0.7  # the hat, with the bore in the middle
	var ang := atan2(p.y, p.x)
	for ring in 3:  # cross-drilled holes, three staggered rings
		var rr := lerpf(DISC_HAT + 0.08, 0.92, ring / 2.0)
		for k in 12:
			var a := TAU * (k + ring / 3.0) / 12.0
			if p.distance_to(Vector2(cos(a), sin(a)) * rr) < 0.028:
				return 0.0
	var slot := fposmod(ang / TAU * 6.0 + (r - DISC_HAT) * 1.6, 1.0)  # curved slots
	if slot < 0.012:
		return 0.45
	return 1.0

func _disc() -> void:
	var h := Image.create(DISC, DISC, false, Image.FORMAT_RGB8)
	var a := Image.create(DISC, DISC, false, Image.FORMAT_RGB8)
	var o := Image.create(DISC, DISC, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var streak: Array[float] = []  # concentric polish marks
	for i in DISC:
		streak.append(rng.randf_range(-0.05, 0.05))
	for y in DISC:
		for x in DISC:
			var px := (x + 0.5) / DISC * 2.0 - 1.0
			var py := (y + 0.5) / DISC * 2.0 - 1.0
			var r := Vector2(px, py).length()
			var t := _disc_height(px, py)
			h.set_pixel(x, y, Color(t, t, t))
			var c: Color
			if r < DISC_HAT:
				c = Color(0.16, 0.16, 0.17)  # dark zinc-plated hat
			else:
				var s := 0.55 + streak[int(r * (DISC - 1)) % DISC]
				var heat := smoothstep(0.75, 0.95, r) * 0.06  # faint heat tint at the rim
				c = Color(s + heat, s, s - heat * 0.5)
			if t < 0.1:
				c = Color(0.03, 0.03, 0.03)
			a.set_pixel(x, y, c)
			# the swept ring is ground steel, the hat zinc with dust on it, the holes dark
			var swept := r >= DISC_HAT and t > 0.5
			var rough := 0.36 + streak[int(r * (DISC - 1)) % DISC] if swept else 0.6
			o.set_pixel(x, y, Color(0.35 if t < 0.1 else (0.75 if t < 0.5 else 1.0), rough, 0.9 if swept else 0.6))
	_save(a, "disc_albedo.png")
	_save(o, "disc_orm.png")
	h.bump_map_to_normal_map(8.0)
	_save(h, "disc_normal.png")

func _flake() -> void:
	var img := Image.create(FLAKE, FLAKE, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for y in range(0, FLAKE, 2):
		for x in range(0, FLAKE, 2):  # 2x2 px flakes, each tilted its own way
			var n := Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7), 1.0).normalized()
			var c := Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5)
			for dy in 2:
				for dx in 2:
					img.set_pixel(x + dx, y + dy, c)
	_save(img, "flake_normal.png")
