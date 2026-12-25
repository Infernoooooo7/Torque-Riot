extends TestCase
## Graphics brief, effect 9: haze in the sky's colour, soft banks of mist, light shafts. No ray marching, little
## overdraw, and nothing in front of rivals or the next corner.

const OPEN := ["glacier_pass", "sakura_heights", "red_mesa", "costa_alta"]
const CLEAR := 45.0  ## m between a bank and any road

func _init() -> void:
	timeout_s = 240.0

func before_each() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func after_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")
	GreyboxArena.force_dressing = false

func _yard(id: String) -> GreyboxArena:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = id
	add_child(a)
	return a

func _circuit(id: String, time: String = RedlineTime.OWN) -> RedlineTrack:
	var t := Redline.make_arena({"track": id, "time": time}) as RedlineTrack
	add_child(t)
	return t

func test_distance_takes_the_skys_colour() -> void:
	var v := Mist.values()
	for id: String in ["desert", "sakura"]:
		var a := _yard(id)
		assert_near(a._env.fog_aerial_perspective, v.sky_by_day, 0.001, id + ": by day")
		GraphicsSettings.set_preset("LOW")
		assert_eq(a._env.fog_aerial_perspective, 0.0, "LOW saves the read of the sky")
		GraphicsSettings.set_preset("MEDIUM")
		a.free()
	var night := _yard("harbor")
	assert_near(night._env.fog_aerial_perspective, v.sky_by_night, 0.001, "a night's haze is lit by its lamps")
	night.free()
	var t := _circuit("glacier_pass")
	assert_near(t._env.fog_aerial_perspective, v.sky_by_day, 0.001, "REDLINE too")
	t.free()

func test_mist_has_the_colour_of_the_haze_and_follows_the_weather() -> void:
	var a := _yard("jungle")
	var c := a._env.fog_light_color.srgb_to_linear()
	assert_near(Mist.sent.x, c.r, 0.001)
	assert_near(Mist.sent.z, c.b, 0.001)
	a.set_rain(true, 0.9)
	var grey := a._env.fog_light_color.srgb_to_linear()
	assert_ne(c, grey, "a storm greys the haze")
	assert_near(Mist.sent.x, grey.r, 0.001, "and the mist with it")
	a.free()

func test_banks_stand_clear_of_every_road() -> void:
	for id: String in OPEN:
		var t := _circuit(id)
		var spots := PackedVector3Array()
		for m in t.world.mist:
			if str(m.name).begins_with("MistBank"):
				spots.append_array(m.get_meta(&"spots"))
		assert_gt(spots.size(), 7, id + ": banks")
		assert_lt(spots.size(), 61, id + ": not a wall of them")
		for p in spots:
			assert_gt(t.world.gap(p, 80.0), CLEAR, "%s: %s" % [id, p])
		t.free()

func test_valley_mist_lies_below_the_road() -> void:
	var seen := 0
	for id: String in OPEN:
		var t := _circuit(id)
		for m in t.world.mist:
			if not str(m.name).begins_with("MistLow"):
				continue
			seen += 1
			var arr := ((m as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			assert_lt(v.size(), 9000, id)
			var over := 0
			for k in v.size():
				if c[k].a > 0.02 and t.world.gap(v[k], 30.0) < 25.0:
					var i := t.path.closest(v[k])
					over += int(v[k].y > t.path.positions[i].y - 3.0)
			assert_eq(over, 0, id + ": none on the road or at its height")
		t.free()
	assert_gt(seen, 2, "valleys to fill")

func test_low_has_neither_mist_nor_shafts() -> void:
	var t := _circuit("glacier_pass")
	assert_gt(t.world.mist.size(), 1)
	for m in t.world.mist:
		assert_true(m.visible, "MEDIUM")
	GraphicsSettings.set_preset("LOW")
	for m in t.world.mist:
		assert_false(m.visible, "LOW")
	t.free()
	var a := _yard("jungle")
	assert_gt(a._fog_cards.size(), 0, "RIOT's day maps have some too")
	assert_false(a._fog_cards[0].visible)
	GraphicsSettings.set_preset("MEDIUM")
	assert_true(a._fog_cards[0].visible)
	a.free()

func test_tunnels_hold_thin_haze() -> void:
	for id: String in ["neon_bay", "crown_city", "costa_alta", "glacier_pass"]:
		var t := _circuit(id)
		var n := 0
		for m in t.world.mist:
			if str(m.name).begins_with("MistTunnel"):
				for p: Vector3 in m.get_meta(&"spots"):
					n += 1
					assert_true(t.covered_at(t.path.closest(p)), id + ": inside")
		assert_gt(n, 3, id)
		t.free()
	assert_lt(Mist.values().tunnel, 0.16, "rivals in there stay plain to see")

func test_sunbeams_fall_where_the_baked_sun_lands() -> void:
	var many := 0
	for id: String in ["crown_city", "costa_alta"]:
		for time: String in [RedlineTime.OWN, "sunset"]:
			var hour := SunShadow.hour_of(id, time)
			var baked := Image.new()
			baked.load_png_from_buffer(FileAccess.get_file_as_bytes(SunShadow.baked_path(id, hour)))
			for b in SunBeams.of(id, hour):
				many += 1
				var mid := posmod(int((b.x + b.y) * 0.5 * baked.get_width()), baked.get_width())
				assert_gt(baked.get_pixel(mid, 8).r, 0.5, "%s %s: light" % [id, hour])
				assert_lt(baked.get_pixel(posmod(int(b.x * baked.get_width()) - 3, baked.get_width()), 8).r, 0.5, "shade before it")
				assert_lt(baked.get_pixel(posmod(int(b.y * baked.get_width()) + 3, baked.get_width()), 8).r, 0.5, "and behind it")
	assert_gt(many, 12)
	var t := _circuit("crown_city")
	assert_gt(t.world.beams.size(), 0)
	assert_true(t.world.beams[0].visible)
	t.set_rain(true, 0.9)
	assert_false(t.world.beams[0].visible, "clouds take them")
	GraphicsSettings.set_preset("HIGH")
	assert_false(t.world.beams[0].visible, "also if the graphics change in the rain")
	t.set_rain(false, 0.0)
	assert_true(t.world.beams[0].visible)
	t.free()
	var night := _circuit("crown_city", "night")
	assert_eq(night.world.beams.size(), 0, "no sun, no beams")
	night.free()

## Where a map's fog tints its sky, the glow round the sun would wash the painted sky out (Volcano went pale).
func test_the_suns_glow_stays_off_a_tinted_sky() -> void:
	GreyboxArena.force_dressing = true
	for id: String in ["volcano", "costa_alta"]:
		var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
		a.theme_id = id
		add_child(a)
		await physics_frames(2)
		if a.theme.fog_sky_affect > 0.0:
			assert_near(a._env.fog_sun_scatter, 0.0, 0.0001, id + ": no glow painted on the sky")
		else:
			assert_gt(a._env.fog_sun_scatter, 0.0, id + ": haze lights up towards the sun")
		a.queue_free()
		await physics_frames(1)
	GreyboxArena.force_dressing = false

## With the sky gone, haze in the sky's colour drew far hills as dark shapes on the fog (and jungle sun shone in the rain).
func test_thick_weather_hides_the_sky_from_the_haze_and_the_sun_from_the_shafts() -> void:
	GreyboxArena.force_dressing = true
	var a := _yard("jungle")
	assert_true(a._cones[0].visible, "sun through the canopy")
	a.set_rain(true, 0.9)
	assert_false(a._cones[0].visible, "not in the rain")
	a.set_rain(false, 0.0)
	assert_true(a._cones[0].visible, "and back")
	a.free()
	var t := _circuit("costa_alta")
	t.set_fog_bank(120.0)
	assert_lt(t._env.fog_aerial_perspective, 0.02, "a fog bank has one colour")
	assert_gt(t._env.fog_aerial_perspective, 0.0, "never quite off: that would be another pipeline, mid-race")
	GraphicsSettings.set_preset("HIGH")
	assert_lt(t._env.fog_aerial_perspective, 0.02, "also after the graphics change")
	GraphicsSettings.set_preset("MEDIUM")
	t.set_fog_bank(0.0)
	assert_near(t._env.fog_aerial_perspective, Mist.values().sky_by_day, 0.001)
	t.free()
	GreyboxArena.force_dressing = false

func test_a_circuit_sends_its_own_haze_when_it_goes_live() -> void:
	var a := _yard("jungle")
	a.free()
	var t := _circuit("red_mesa")
	var c := t._env.fog_light_color.srgb_to_linear()
	assert_near(Mist.sent.x, c.r, 0.001, "not the last world's")
	assert_near(Mist.sent.z, c.b, 0.001)
	t.free()
