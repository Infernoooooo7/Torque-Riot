extends TestCase
## Graphics brief, effect 8: rim light. pow(1 - N.V, power) x colour x intensity: the sky's colour along every car, a
## brighter one of their own on pickups, and a short flash over a car that boosts or raises its shield.

const NIGHTS: PackedStringArray = ["harbor", "neon", "neon_bay"]
const HOLD := 40  ## ticks of drift: enough for a boost, with DriveHarness's run-up

func _init() -> void:
	timeout_s = 240.0

func before_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("HIGH")

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func _sky(theme: MapTheme) -> Vector3:
	var e := Environment.new()
	e.fog_light_color = theme.fog_color
	FilmTone.dress(e, theme.exposure)
	Bloom.dress(e, Bloom.white_light(theme))
	return EdgeLight.of_sky(e)

func _most(v: Vector3) -> float:
	return maxf(v.x, maxf(v.y, v.z))

func _source(m: Material) -> String:
	return FileAccess.get_file_as_string((m as ShaderMaterial).shader.resource_path) if m is ShaderMaterial else ""

# ------------------------------------------------------------------ the sky's light on cars

func test_it_starts_from_the_numbers_of_the_brief() -> void:
	var v := EdgeLight.values()
	assert_near(v.power, 4.0, 0.001, "power")
	assert_near(v.by_day, 0.3, 0.001, "intensity")
	assert_true(v.by_night > 0.05 and v.by_night <= v.by_day, "a night sky gives less, and still some")

func test_every_map_tints_it_with_its_own_sky() -> void:
	for f in DirAccess.get_files_at("res://data/maps"):
		var theme: MapTheme = load("res://data/maps/" + f)
		var id := f.get_basename()
		var got := _sky(theme)
		var haze := theme.fog_color.srgb_to_linear()
		var most := maxf(haze.r, maxf(haze.g, haze.b))
		assert_true(_most(got) > 0.05 and _most(got) <= 0.301, "%s: %.2f" % [id, _most(got)])
		for i in 3:
			assert_true(got[i] <= _most(got) * lerpf(1.0, haze[i] / most, 0.4), "%s: channel %d follows the sky" % [id, i])
	assert_lt(_most(_sky(load("res://data/maps/neon.tres"))), _most(_sky(load("res://data/maps/winter.tres"))), "night and day")

func test_the_world_on_the_screen_sends_its_sky() -> void:
	GreyboxArena.force_dressing = true
	var yard: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	yard.theme_id = "desert"
	add_child(yard)
	await physics_frames(1)
	var want := EdgeLight.of_sky(yard._env)
	assert_true(Vector3(EdgeLight.sent_sky.x, EdgeLight.sent_sky.y, EdgeLight.sent_sky.z).is_equal_approx(want), "a yard's")
	assert_near(EdgeLight.sent_sky.w, EdgeLight.values().power, 0.001)
	yard.queue_free()
	await physics_frames(1)
	var road := RedlineTrack.new()
	road.track_def = load("res://data/redline/tracks/neon_bay.tres")
	add_child(road)
	await physics_frames(1)
	var night := EdgeLight.of_sky(road._env)
	assert_true(Vector3(EdgeLight.sent_sky.x, EdgeLight.sent_sky.y, EdgeLight.sent_sky.z).is_equal_approx(night), "a circuit's")
	assert_false(night.is_equal_approx(want))
	road.queue_free()

func test_every_car_wears_it() -> void:
	var cars := Prefs.GARAGE.CARS
	for car in cars.count():
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": car, "paint": 1}, 0)
		assert_true(_source(v.paint_material()).contains("edge_of_sky("), "RIOT: %s" % cars.ids[car])
		v.queue_free()
	var v := RedlineCarVisual.new()
	add_child(v)
	v.setup_preview()
	for s in RedlineCars.cars():
		v.show_car(s)
		assert_true(_source(v.paint_material()).contains("edge_of_sky("), "REDLINE: %s" % s.id)
	v.queue_free()
	assert_true(FileAccess.get_file_as_string("res://src/shaders/redline/civilian.gdshader").contains("edge_of_sky("), "ordinary traffic")

## On white paint the sky at the edge would be light on top of light: a glowing outline.
func test_white_paint_takes_none_and_undersides_neither() -> void:
	var code := FileAccess.get_file_as_string("res://src/shaders/edge.gdshaderinc")
	assert_true(code.contains("vec3 skin") and code.contains("float up"), "it asks for the paint and for the way it faces")
	for f: String in ["res://src/kart/car_paint.gdshader", "res://src/redline/cars/paint.gdshader"]:
		var body := FileAccess.get_file_as_string(f)
		var at := body.find("\tEMISSION")
		assert_true(at > 0 and body.substr(at).contains("ao"), "%s: none in the car's own shade" % f)

func test_a_finish_never_costs_another_shader() -> void:
	var seen := {}
	for car in [0, 2, 3]:
		for finish in Prefs.GARAGE.finish_names.size():
			var v := KartVisual.new()
			add_child(v)
			v.look = {"car": car, "finish": finish}
			v.setup_preview()
			seen[ShaderLook.key(ShaderLook.of(v.paint_material()))] = true
			v.queue_free()
	assert_eq(seen.size(), 1, "one shader for RIOT's own bodies, whatever the finish")

# ------------------------------------------------------------------ pickups

func test_pickups_gleam_brighter_and_in_their_own_colour() -> void:
	var v := EdgeLight.values()
	assert_gt(v.pickup, v.by_day * 2.0, "brighter than a car")
	assert_lt(v.pickup_power, v.power, "and broader")
	var crate := CombatSystem._crate_mesh(false)
	for look: Array in [["crate box", crate.surface_get_material(0), 1], ["crate frame", crate.surface_get_material(1), 1],
			["shield", FxLooks.token(CombatSystem.SHIELD_COLOR), 2], ["bolt", BoltRush.bolt_material(), 0]]:
		var m := look[1] as ShaderMaterial
		assert_true(m != null and m.shader == PickupLook.SHADER, "%s: the shared shader" % look[0])
		if m == null:
			continue
		var c := (m.get_shader_parameter(&"edge") as Color).srgb_to_linear()
		assert_gt(c[look[2]], 0.3, "%s: a bright edge" % look[0])
		assert_true(c[look[2]] >= maxf(c.r, maxf(c.g, c.b)) - 0.001, "%s: in its own colour" % look[0])

# ------------------------------------------------------------------ the flash

func _flash(v: KartVisual) -> float:
	var f: Variant = (v.paint_material() as ShaderMaterial).get_shader_parameter(&"flash")
	return _most(f) if f is Vector3 else 0.0

func test_a_boost_flashes_the_body_and_fades() -> void:
	var world := DriveHarness.flat_world(self)
	var kart := DriveHarness.spawn(world, Vector3(0, 0.5, 20))
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 60)
	assert_eq(_flash(kart.visual), 0.0, "none without a boost")
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0, true), int(kart.tuning.drift_tiers[0] * 60.0) + HOLD)
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 6)
	assert_true(kart.is_boosting(), "the drift paid off")
	assert_gt(_flash(kart.visual), 0.2, "a flash as it starts")
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), ceili(EdgeLight.values().flash_time * 60.0) + 2)
	assert_eq(_flash(kart.visual), 0.0, "short")
	world.queue_free()

func test_nitro_flashes_the_body_and_every_level_again() -> void:
	var w := RedlineCourse.world(self)
	RedlineCourse.flat(w)
	var c := RedlineCourse.car(w, "falcata_v10")
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), 90)
	c.nitro = 1.0
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.0, false, true), 2)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), 2)
	assert_true(c.nitro_active)
	assert_gt(_flash(c.visual), 0.2, "lit")
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), 40)
	assert_eq(_flash(c.visual), 0.0, "short")
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.0, false, true), 2)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), 2)
	assert_gt(c.nitro_level, RedlineCar.BURN, "tapped again")
	assert_gt(_flash(c.visual), 0.2, "and again")
	w.queue_free()

func test_a_shield_flashes_the_body() -> void:
	var s := CombatHarness.session(self)
	s.create_presentation(false)
	var id := CombatHarness.kart(s, Vector3(0, 0.5, 0), 0.0, "K")
	await physics_frames(int(s.mode.def.spawn_shield * 60.0) + 90)
	var v := (s.karts[id] as Kart).visual
	assert_eq(_flash(v), 0.0, "the shield it starts with is over")
	s.combat.host_spawn_shield((s.karts[id] as Kart).get_kart_position())
	await physics_frames(3)
	assert_gt(s.combat.hull(id).shield_hp, 0.0, "picked up")
	assert_gt(_flash(v), 0.2, "it shows on the car")
	var f: Vector3 = (v.paint_material() as ShaderMaterial).get_shader_parameter(&"flash")
	assert_true(f.z > f.x * 2.0, "in the shield's blue: %s" % f)
	s.queue_free()

# ------------------------------------------------------------------ settings

func test_it_is_a_setting() -> void:
	assert_false(GraphicsSettings.PRESETS.find("LOW").edge_light)
	for p: String in ["MEDIUM", "HIGH", "ULTRA"]:
		assert_true(GraphicsSettings.PRESETS.find(p).edge_light, p)
	EdgeLight.live(Environment.new())
	assert_gt(EdgeLight.sent_sky.x, 0.0)
	assert_gt(EdgeLight.sent_lamp.x, 0.0)
	GraphicsSettings.set_override("edge_light", false)
	assert_eq(Vector3(EdgeLight.sent_sky.x, EdgeLight.sent_sky.y, EdgeLight.sent_sky.z), Vector3.ZERO, "Settings > Graphics > Rim light")
	assert_eq(EdgeLight.sent_lamp.x, 0.0)
	var flash := EdgeFlash.new()
	flash.start(Color.CYAN)
	assert_eq(flash.left, 0.0, "nor a flash")
	assert_true(EffectCost.EFFECTS.values().any(func(e: Array) -> bool: return e[0] == "edge_light"), "the speed test measures it")
