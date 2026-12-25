extends TestCase
## Graphics brief, effect 7: only things that give light glow. The Mobile renderer cuts all light off at 2.0, where a
## white wall in the sun is too, so the glow only runs on maps dark enough to tell the two apart. Lamps are too small
## for it (it looks at blocks of 4x4 pixels): they carry a soft light of their own, on every map and every preset.

const DARK: PackedStringArray = ["harbor", "neon", "neon_bay", "galactic", "underwater", "volcano"]
const DAZZLING: PackedStringArray = ["winter", "glacier_pass", "costa_alta"]  ## snow and white walls in the sun
const LEAST := 2.0
const MOST := 6.0
const HOLD := 40  ## ticks: long enough for a drift worth a boost, with DriveHarness's run-up

func _init() -> void:
	timeout_s = 240.0

func before_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("HIGH")

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func _env(theme: MapTheme) -> Environment:
	var e := Environment.new()
	FilmTone.dress(e, theme.exposure)
	Bloom.dress(e, Bloom.white_light(theme))
	return e

func _themes() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at("res://data/maps"):
		out[f.get_basename()] = load("res://data/maps/" + f)
	for f in DirAccess.get_files_at("res://data/redline/worlds"):
		var own := load("res://data/redline/worlds/" + f) as RedlineWorldLook
		for time: String in RedlineTime.ids():
			out["redline %s %s" % [f.get_basename(), time]] = RedlineTime.apply(own, time)
	return out

# ------------------------------------------------------------------ which light glows

func test_white_things_in_the_sun_never_glow() -> void:
	for curve: bool in [true, false]:
		GraphicsSettings.set_override("aces", curve)
		var all := _themes()
		for id: String in all:
			var theme := all[id] as MapTheme
			var e := _env(theme)
			var most := FilmTone.RANGE * e.tonemap_exposure  # the brightest light there is, as the glow sees it
			var white := theme.white * theme.sun_energy * e.tonemap_exposure
			if e.glow_enabled:
				assert_gt(e.glow_hdr_threshold, 0.999, "%s: near 1, never under it" % id)
				assert_gt(e.glow_hdr_threshold, white, "%s: over the whitest thing in its sun" % id)
				assert_gt(e.glow_hdr_threshold, e.tonemap_exposure, "%s: over plain white writing" % id)
				assert_lt(e.glow_hdr_threshold + e.glow_hdr_scale, most + 0.001, "%s: a lamp glows with all it has" % id)
				assert_gt(e.glow_hdr_scale, 0.1, "%s: it sets in softly" % id)
			else:
				assert_gt(white, most * 0.7, "%s: as bright as day, else it would glow" % id)
			assert_eq(e.glow_bloom, 0.0, "%s: nothing under the threshold" % id)

func test_dark_maps_and_nights_glow() -> void:
	var all := _themes()
	for id: String in all:
		var e := _env(all[id])
		if DARK.has(id) or (all[id] as MapTheme).night:
			assert_true(e.glow_enabled, "%s glows" % id)
			assert_lt(e.glow_hdr_threshold, 1.4, "%s: near 1" % id)
		elif DAZZLING.has(id):
			assert_false(e.glow_enabled, "%s: snow and white walls would glow" % id)

func test_every_view_wears_it() -> void:
	GreyboxArena.force_dressing = true
	var yard: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	yard.theme_id = "neon"
	add_child(yard)
	var road := RedlineTrack.new()
	road.track_def = load("res://data/redline/tracks/neon_bay.tres")
	add_child(road)
	await physics_frames(1)
	for a: GreyboxArena in [yard, road]:
		assert_true(a._env.glow_enabled and a._env.glow_bloom == 0.0, "%s glows by the same rule" % a.theme_id)
		assert_ne(a._env.background_mode, Environment.BG_CANVAS, "%s: the HUD is laid over the glow" % a.theme_id)
	GraphicsSettings.set_preset("LOW")
	for a: GreyboxArena in [yard, road]:
		assert_false(a._env.glow_enabled, "%s: LOW has none" % a.theme_id)
	yard.queue_free()
	road.queue_free()

func test_passes_follow_the_preset() -> void:
	var neon: MapTheme = load("res://data/maps/neon.tres")
	var last := {}
	for preset: String in ["MEDIUM", "HIGH"]:
		GraphicsSettings.set_preset(preset)
		var e := _env(neon)
		var used := 0
		for i in Environment.new().get_property_list().filter(func(d: Dictionary) -> bool: return str(d["name"]).begins_with("glow_levels/")).size():
			if e.get_glow_level(i) > 0.0:
				used = i + 1
		last[preset] = used
	assert_gt(last["MEDIUM"], 1, "MEDIUM blurs a little")
	assert_gt(last["HIGH"], last["MEDIUM"], "HIGH further out")

func test_sources_give_two_to_six() -> void:
	var b := Bloom.values()
	var gives := {"head lamps": RedlineMaterials.RULES.head_energy, "day lamps": RedlineMaterials.RULES.drl_energy, "brake lamps": RedlineMaterials.RULES.brake_energy,
		"RIOT's brake lamps": KartVisual.brake_material().emission_energy_multiplier, "shield token": FxLooks.token(Color.CYAN).get_shader_parameter(&"energy"),
		"bolt": BoltRush.bolt_material().get_shader_parameter(&"energy"), "crate": (CombatSystem._crate_mesh(false).surface_get_material(1) as ShaderMaterial).get_shader_parameter(&"energy"),
		"start lights": RaceTrack.LIGHT_ENERGY, "flame": b.flame}
	for what: String in gives:
		assert_true(float(gives[what]) >= LEAST and float(gives[what]) <= MOST, "%s: %.1f" % [what, gives[what]])
	assert_gt(RedlineMaterials.RULES.brake_energy, RedlineMaterials.RULES.tail_energy * 3.0, "braking shows")

## White paint right under a lamp gives back a lot of light, and is still paint.
func test_paint_under_a_lamp_never_glows() -> void:
	var code := FileAccess.get_file_as_string("res://src/shaders/lit.gdshaderinc")
	var most := _const_in(code, "LIT_MOST")
	assert_gt(most, 0.5, "it is still well lit")
	var all := _themes()
	for id: String in all:
		var e := _env(all[id])
		if e.glow_enabled:
			assert_lt(most * e.tonemap_exposure, e.glow_hdr_threshold * 0.95, "%s: under what glows" % id)
	for f: String in ["redline/road", "redline/strip", "redline/yard", "race_road"]:
		var body := FileAccess.get_file_as_string("res://src/shaders/%s.gdshader" % f)
		var at := body.find("\tEMISSION")
		assert_true(at > 0 and body.substr(at, body.find("\n", at) - at).contains("lit_by("), "%s: its lamp light goes through the limit" % f)

func _const_in(code: String, what: String) -> float:
	var re := RegEx.create_from_string("const float %s = ([0-9.]+);" % what)
	var hit := re.search(code)
	return hit.get_string(1).to_float() if hit != null else -1.0

# ------------------------------------------------------------------ lamps

## The lamps in a halo mesh, without the ribbons behind them: [[where, kind, which way, whose], ...].
func _spots(m: Mesh) -> Array:
	var arr := m.surface_get_arrays(0)
	var out := []
	for i in range(0, (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), Halo.CORNERS):
		var kind := int((arr[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[i].y)
		if kind != Halo.TRAIL:
			out.append([arr[Mesh.ARRAY_VERTEX][i], kind, arr[Mesh.ARRAY_NORMAL][i], roundi((arr[Mesh.ARRAY_COLOR] as PackedColorArray)[i].a * Halo.KINDS)])
	return out

func test_every_car_carries_the_light_of_its_lamps() -> void:
	GraphicsSettings.set_preset("LOW")
	for s in RedlineCars.cars():
		var v := RedlineCarVisual.new()
		add_child(v)
		v.setup_preview()
		v.show_car(s)
		var h := v.halo()
		assert_true(h != null and h.visible, "%s: on every preset" % s.id)
		assert_eq(h.mesh.get_surface_count(), 1, "%s: one draw" % s.id)
		var at := _spots(h.mesh)
		assert_eq(at.size(), 4, "%s: four lamps" % s.id)
		for l in v.headlight_points() + v.taillight_points():
			var tail := l.name.begins_with("Tail")
			var hits := at.filter(func(a: Array) -> bool: return (h.global_transform * (a[0] as Vector3)).distance_to(l.global_position) < 0.01 and a[1] == (Halo.TAIL if tail else Halo.HEAD))
			assert_eq(hits.size(), 1, "%s: at %s" % [s.id, l.name])
			assert_gt((hits[0][2] as Vector3).z * (1.0 if tail else -1.0), 0.9, "%s: %s shines away from the car" % [s.id, l.name])
		v.queue_free()
	var cars := Prefs.GARAGE.CARS
	for car in cars.count():
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": car}, 0)
		var h := v.halo()
		assert_true(h != null and h.visible, "%s: in RIOT too" % cars.ids[car])
		if h != null and cars.spec(car).is_empty():
			var box := (v.get_node(^"Body") as Node3D).find_children("*", "MeshInstance3D", true, false).reduce(func(b: AABB, n: Node) -> AABB:
				return b.merge((v.global_transform.affine_inverse() * (n as MeshInstance3D).global_transform) * (n as MeshInstance3D).get_aabb()), AABB(Vector3(0, 0.4, 0), Vector3.ZERO)) as AABB
			assert_gt(_spots(h.mesh).size(), 1, "%s: at least one lamp at each end" % cars.ids[car])
			for a: Array in _spots(h.mesh):
				var end := box.end.z if a[1] == Halo.TAIL else -box.position.z
				assert_lt(absf(absf((a[0] as Vector3).z) - end), 0.35, "%s: at the end of the car (%s of %s)" % [cars.ids[car], a[0], box])
		v.queue_free()

func test_brake_lamps_answer_the_pedal() -> void:
	var s := CombatHarness.session(self)
	var ids := [CombatHarness.kart(s, Vector3(-6, 0.5, 0), 0.0, "Own body"), CombatHarness.kart(s, Vector3(6, 0.5, 0), 0.0, "Shell")]
	(s.karts[ids[0]] as Kart).visual.apply_look({"car": 1}, 0)
	(s.karts[ids[1]] as Kart).visual.apply_look({"car": Prefs.GARAGE.CARS.index_of("falcata_v10")}, 0)
	var press := func() -> Array:
		return ids.map(func(id: int) -> float: return float((s.karts[id] as Kart).visual.halo().get_instance_shader_parameter(&"braking")))
	for step: Array in [[1.0, 60, 0.0], [-1.0, 10, 1.0], [0.0, 25, 0.0]]:
		for id: int in ids:
			s.host_set_frame(id, InputFrame.make(step[0]))
		await physics_frames(step[1])
		assert_eq(press.call(), [step[2], step[2]], "throttle %.0f" % step[0])
	s.queue_free()
	var w := RedlineCourse.world(self)
	RedlineCourse.flat(w)
	var car := RedlineCourse.car(w, "falcata_v10")
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 90)
	assert_eq((car.visual as RedlineCarVisual).halo().get_instance_shader_parameter(&"braking"), 0.0, "REDLINE: off under power")
	await RedlineCourse.drive(self, car, InputFrame.make(-1.0), 10)
	assert_eq((car.visual as RedlineCarVisual).halo().get_instance_shader_parameter(&"braking"), 1.0, "REDLINE: on the brakes")
	w.queue_free()

func test_ghosts_and_a_switched_off_setting_have_no_halo() -> void:
	var v := KartVisual.new()
	add_child(v)
	v.setup_preview()
	v.apply_look({"car": 2}, 0)
	v.set_ghost_look(true)
	assert_false(v.halo().visible, "a ghost has no lamps lit")
	v.set_ghost_look(false)
	assert_true(v.halo().visible)
	GraphicsSettings.set_override("lamp_halos", false)
	assert_false(v.halo().visible, "Settings > Graphics > Light round lamps")
	v.queue_free()

## Far lamps stay a point of light, near ones never blind: the strength belongs to the map, not to the car.
func test_lamps_shine_brighter_in_the_dark() -> void:
	var day := Bloom.halo_of(Bloom.white_light(load("res://data/maps/winter.tres")))
	var night := Bloom.halo_of(Bloom.white_light(load("res://data/maps/neon.tres")))
	assert_gt(night.x, day.x * 1.5, "head and tail lamps")
	assert_gt(day.y, day.x, "by day it is the brakes you see")
	assert_gt(day.y, 0.2, "and you do see them")

func test_boost_flame_burns_while_boosting() -> void:
	GreyboxArena.force_dressing = true
	var world := DriveHarness.flat_world(self)
	var kart := DriveHarness.spawn(world, Vector3(0, 0.5, 20))
	var flames := kart.visual.boost_flames()
	assert_gt(flames.size(), 0, "at the exhaust")
	assert_false(flames[0].visible, "no flame, no draw")
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 60)
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0, true), int(kart.tuning.drift_tiers[0] * 60.0) + HOLD)
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 6)
	assert_true(kart.is_boosting(), "the drift paid off")
	assert_true(flames[0].visible, "a flame while it lasts")
	assert_gt(float(flames[0].get_instance_shader_parameter(&"power")), 0.3, "that means it")
	await DriveHarness.drive(self, kart, InputFrame.make(0.0), int(kart.tuning.boost_duration[2] * 60.0) + 40)
	assert_false(kart.is_boosting())
	assert_false(flames[0].visible, "out again")
	world.queue_free()

func test_all_traffic_lamps_are_one_draw() -> void:
	GreyboxArena.force_dressing = true
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "costa_alta", "bots": 0, "seed": 7, "map": "harbor", "race_laps": 1, "traffic": "busy"}, {1: {"name": "Tester"}})
	await physics_frames(2)
	var view := s.arena.find_child("Traffic", true, false) as RedlineCivilianView
	assert_true(view != null, "there is traffic")
	if view != null:
		var lamps := view.find_child("Lamps", true, false) as MultiMeshInstance3D
		assert_true(lamps != null, "one layer for every kind of car")
		if lamps != null:
			assert_eq(lamps.multimesh.mesh.get_surface_count(), 1)
			assert_eq(lamps.multimesh.instance_count, view.street.count())
			_check_street(lamps.multimesh.mesh)
	s.queue_free()

## Each kind of car's own lamps, where its model has them.
func _check_street(m: Mesh) -> void:
	var r := RedlineCivilians.RULES
	var spots := _spots(m)
	for k in r.kinds.size():
		var scene := (load(RedlineCivilianView.DIR % r.kinds[k]) as PackedScene).instantiate()
		var arr := (scene.find_child("Near", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)
		scene.free()
		for kind: int in [Halo.HEAD, Halo.TAIL]:
			var glass := RedlineCivilianView.KINDS.find("light_head" if kind == Halo.HEAD else "light_tail")
			var box := AABB(Vector3.INF, Vector3.ZERO)
			for i in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
				var p := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i]
				if p.x > 0.0 and roundi((arr[Mesh.ARRAY_COLOR] as PackedColorArray)[i].g * 255.0) == glass:
					box = AABB(p, Vector3.ZERO) if box.position == Vector3.INF else box.expand(p)
			var mine := spots.filter(func(a: Array) -> bool: return a[1] == kind and a[3] == k)
			assert_eq(mine.size(), 2, "%s: a pair" % r.kinds[k])
			for a: Array in mine:
				var at := (a[0] as Vector3) * Vector3(signf((a[0] as Vector3).x), 1, 1)
				assert_true(box.grow(0.06).has_point(at), "%s: %s in %s" % [r.kinds[k], at, box])

func test_pickups_glow_and_a_bait_crate_does_not() -> void:
	GreyboxArena.force_dressing = true
	var s := CombatHarness.session(self)
	var c := s.combat
	var real := c._make_crate_visual(Vector3(0, 0, 0), false)
	var bait := c._make_crate_visual(Vector3(4, 0, 0), true)
	assert_true(real.find_child("Halo", true, false) != null, "seen across the yard")
	assert_true(bait.find_child("Halo", true, false) == null, "the tell")
	c._add_shield_pickup(99, Vector3(8, 0, 0))
	assert_true((c.shield_pickups[99] as Node3D).find_child("Halo", true, false) != null, "shields too")
	s.queue_free()

## ACES turns the brightest lights white: right for a headlight, wrong for a crate you know by its green.
func test_pickups_keep_their_colour() -> void:
	for m: ShaderMaterial in [CombatSystem._crate_mesh(false).surface_get_material(1), FxLooks.token(CombatSystem.SHIELD_COLOR)]:
		var light := (m.get_shader_parameter(&"lamp") as Color).srgb_to_linear() * float(m.get_shader_parameter(&"energy"))
		var most := maxf(light.r, maxf(light.g, light.b))
		assert_true(most > 1.1 and most < 1.5, "over plain white, far from the limit: %s" % light)
		assert_lt(light.r, most * 0.1, "no red in it")
		var own := (m.get_shader_parameter(&"body") as Color).srgb_to_linear()
		assert_lt(maxf(own.r, maxf(own.g, own.b)), 0.1, "and the sun doesn't wash it out")

func test_a_halo_stands_clear_of_the_crate() -> void:
	var share := _const_in(FileAccess.get_file_as_string("res://src/shaders/lamp_halo.gdshader"), "PULL_SHARE")
	assert_gt(share * CombatSystem.PICKUP_HALO, CombatSystem.CRATE_SIZE * sqrt(3.0) * 0.5, "in front of its nearest corner")
