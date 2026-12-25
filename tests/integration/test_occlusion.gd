extends TestCase
## Graphics brief, effect 5: shade where light hardly gets, all of it baked or a soft patch (the Mobile renderer
## has no screen-space occlusion). Things stand on the ground instead of floating over it, nothing gets a black
## halo, and fog takes the shade away like everything else.

const OPEN := 0.97
const YARDS: PackedStringArray = ["harbor", "winter", "crown_city", "volcano"]

func before_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func _yard(id: String) -> GreyboxArena:
	GreyboxArena.force_dressing = true
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = id
	add_child(a)
	return a

func _circuit(id: String, theme: String) -> RaceTrack:
	GreyboxArena.force_dressing = true
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/%s.tres" % id)
	t.theme_id = theme
	add_child(t)
	return t

func _materials(g: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	if g.material_override != null:
		out.append(g.material_override)
	var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else null
	if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	if mesh != null:
		for i in mesh.get_surface_count():
			if mesh.surface_get_material(i) != null:
				out.append(mesh.surface_get_material(i))
	return out

## A multiplied layer can't fade into fog on this renderer: far walls stood on hard black lines.
func test_no_ground_shade_stays_black_in_fog() -> void:
	var arenas: Array[GreyboxArena] = [_yard("harbor"), _circuit("scrap_alley", "scrapyard")]
	await physics_frames(1)
	for a in arenas:
		var shades := 0
		for n: Node in a.find_children("*", "GeometryInstance3D", true, false):
			for m: Material in _materials(n as GeometryInstance3D):
				var sm := m as StandardMaterial3D
				if sm == null:
					continue
				assert_ne(sm.blend_mode, BaseMaterial3D.BLEND_MODE_MUL, "%s fades with the fog" % n.name)
				if sm.resource_name == BakedAO.NAME:
					shades += 1
					assert_eq(sm.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "%s is laid over the ground" % n.name)
					assert_near(sm.albedo_color.get_luminance(), 0.0, 0.001, "%s takes light away, adds no colour" % n.name)
					assert_false(sm.disable_fog, "%s is seen through the fog like the ground" % n.name)
		assert_gt(shades, 0, "%s has shade on its ground" % a.theme_id)
		a.queue_free()

## Every piece of cover that stands on the ground, in the yards and beside the circuits.
func test_cover_stands_in_its_own_shade() -> void:
	for a: GreyboxArena in [_yard("harbor"), _circuit("riot_ring", "winter")]:
		await physics_frames(1)
		var mi := a.find_child("CoverAO", true, false) as MeshInstance3D
		assert_true(mi != null, "%s: shade round the cover" % a.theme_id)
		if mi == null:
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var dark := strip_darkness(mi)
		for b in ThemeKit.bodies(a, "Container"):
			if b.position.y > 2.0:
				continue  # stands on another one
			var darkest := 0.0
			var past := 0.0  # how far the shade reaches past the foot
			for i in v.size():
				var p := b.transform.affine_inverse() * v[i]
				var out := maxf(absf(p.x) - GreyboxArena.COVER.x * 0.5, absf(p.z) - GreyboxArena.COVER.z * 0.5)
				if out < 0.05 and out > -0.05:
					darkest = maxf(darkest, dark[i])
				elif out > 0.05 and out < 3.0 and dark[i] < 0.01:
					past = maxf(past, out)
			assert_gt(darkest, 0.3, "%s %s: dark at its foot" % [a.theme_id, b.name])
			assert_gt(past, 0.5, "%s %s: and soft (%.2f m)" % [a.theme_id, b.name, past])
		a.queue_free()

## The yard's floor knows how much sky each spot sees past the walls and the cover: only light from all round is
## taken away there, so ground in the sun has no dark edge.
func test_yard_floor_sees_less_sky_beside_walls_and_cover() -> void:
	for id in YARDS:
		var a := _yard(id)
		await physics_frames(1)
		var tex := (a._floor_mat as ShaderMaterial).get_shader_parameter("light_tex") as Texture2D
		var img := tex.get_image()
		var half := a.tiles * a.tile_size * 0.5
		var sky := func(p: Vector3) -> float:
			var px := Vector2(p.x + half, p.z + half) / (half * 2.0) * Vector2(img.get_size())
			return img.get_pixel(clampi(int(px.x), 0, img.get_width() - 1), clampi(int(px.y), 0, img.get_height() - 1)).a
		assert_lt(sky.call(Vector3(half - 0.3, 0, 20.0)), 0.75, "%s: beside a wall" % id)
		assert_lt(sky.call(Vector3(half - 0.3, 0, half - 0.3)), 0.6, "%s: darkest in a corner" % id)
		var open := Vector3(0, 0, half * 0.62)
		assert_gt(sky.call(open), OPEN - 0.05, "%s: open ground" % id)
		for b in ThemeKit.bodies(a, "Container"):
			if b.position.y < 2.0:
				var beside := b.transform * Vector3(0, 0, GreyboxArena.COVER.z * 0.5 + 0.35)
				assert_lt(sky.call(beside), 0.8, "%s: beside %s" % [id, b.name])
				assert_gt(sky.call(beside), 0.35, "%s: but never black" % id)
		a.queue_free()

func test_circuits_leave_their_floor_open() -> void:
	var t := _circuit("riot_ring", "winter")
	await physics_frames(1)
	var img := ((t._floor_mat as ShaderMaterial).get_shader_parameter("light_tex") as Texture2D).get_image()
	assert_near(img.get_pixel(20, 20).a, 1.0, 0.01, "the barriers' strips do it there")
	t.queue_free()

## Under every car on every level, RIOT's own bodies and the REDLINE shells alike.
func test_every_car_has_a_soft_shadow_under_it() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "scrap_brawl", "bots": 3, "seed": 5}, {1: {"name": "Me"}})
	await physics_frames(2)
	var cars := Prefs.GARAGE.CARS
	for car: int in [0, 1, 8, cars.ids.find("falcata_v10")]:
		var v: KartVisual = (s.karts[s.local_kart_id] as Kart).visual
		v.apply_look({"car": car, "paint": 2}, 0)
		for preset in ["LOW", "MEDIUM", "HIGH", "ULTRA"]:
			GraphicsSettings.set_preset(preset)
			var under := v.ground_shadow()
			assert_true(under != null and under.is_visible_in_tree(), "%s on %s" % [cars.ids[car], preset])
			var wide := (under.global_basis * Vector3(under.get_aabb().size.x, 0, 0)).length()
			assert_gt(wide, 1.1, "%s: as wide as the car" % cars.ids[car])
			assert_lt(wide, 2.4, cars.ids[car])
			assert_lt(under.global_position.y - v.global_position.y, 0.08, "on the ground")
	GraphicsSettings.set_override("blob_shadows", false)
	assert_false((s.karts[s.local_kart_id] as Kart).visual.ground_shadow().visible, "its own switch")
	s.queue_free()

func test_the_shadow_fades_in_the_air_and_is_back_on_the_ground() -> void:
	var world := DriveHarness.flat_world(self)
	var k := DriveHarness.spawn(world, Vector3(0, 14, 0))
	await DriveHarness.settle(self, k, 45)
	assert_false(k.is_grounded(), "still falling")
	assert_gt(k.visual.ground_shadow().transparency, 0.9, "gone in the air")
	await DriveHarness.settle(self, k, 120)
	assert_true(k.is_grounded(), "landed")
	assert_near(k.visual.ground_shadow().transparency, 0.0, 0.01, "back on the ground")
	world.queue_free()

## Switched off it leaves nothing behind: no strips, and shaders told to see open sky.
func test_occlusion_is_a_setting() -> void:
	var a := _yard("harbor")
	await physics_frames(1)
	var strip := a.find_child("CoverAO", true, false) as MeshInstance3D
	assert_true(strip.visible)
	assert_gt(ShadeValues.sent.x, 0.5)
	GraphicsSettings.set_override("occlusion", false)
	assert_false(strip.visible)
	assert_near(ShadeValues.sent.x, 0.0, 0.001)
	for p in GraphicsSettings.PRESETS.presets:
		assert_true(p.occlusion and p.blob_shadows, "%s has it" % p.name)
	assert_true(EffectCost.EFFECTS.values().any(func(e: Array) -> bool: return e[0] == "occlusion"), "the speed test measures it")
	a.queue_free()

# ---------------------------------------------------------------- worked into the models

## The nine bodies built for RIOT: dark where light can't get (cockpit, arches, under the wing), untouched where
## it can, and what they wear shows it.
func test_own_bodies_carry_their_shade() -> void:
	var cars := Prefs.GARAGE.CARS
	for car: int in cars.built_for_riot():
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": car, "paint": 2}, 0)
		var darkest := 1.0
		var brightest := 0.0
		var sum := 0.0
		var n := 0
		for mi: MeshInstance3D in v._body.find_children("*", "MeshInstance3D", true, false):
			if mi.name.begins_with("HullPlate") or mi == v.far_body() or mi == v.halo() or (v.turret != null and v.turret.is_ancestor_of(mi)):
				continue  # plates come off, a halo is light
			for s in mi.mesh.get_surface_count():
				var kind := KartVisual.surface_kind(mi.mesh.surface_get_name(s))
				if kind in ["glass", "headlight", "taillight"]:
					continue
				var c: Variant = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
				assert_true(c != null and not (c as PackedColorArray).is_empty(), "%s %s: %s has shade" % [cars.ids[car], mi.name, kind])
				if c == null:
					continue
				for one: Color in c:
					darkest = minf(darkest, one.r)
					brightest = maxf(brightest, one.r)
					sum += one.r
					n += 1
				var m := mi.get_active_material(s)
				var shows := CarPaint.SHADER.code.contains("ao = min(COLOR.r") if m is CarPaint else (m as BaseMaterial3D).vertex_color_use_as_albedo
				assert_true(shows, "%s: %s shows it" % [cars.ids[car], kind])
		assert_lt(darkest, 0.6, "%s: dark somewhere" % cars.ids[car])
		assert_gt(darkest, 0.25, "%s: never black" % cars.ids[car])
		assert_gt(brightest, 0.97, "%s: open somewhere" % cars.ids[car])
		assert_gt(sum / maxf(n, 1), 0.6, "%s: not dark all over" % cars.ids[car])
		v.free()

## Every scan came with a picture of its own occlusion; it was read for roughness only.
func test_scanned_props_use_their_own_occlusion() -> void:
	for slug: String in (load("res://tools/models/bake_props.gd") as GDScript).get_script_constant_map()["BUDGET"]:
		if not DirAccess.get_files_at("res://assets/models/%s/textures" % slug).has("%s_arm_2k.jpg" % slug) \
				and not Array(DirAccess.get_files_at("res://assets/models/%s/textures" % slug)).any(func(f: String) -> bool: return f.contains("_arm_")):
			continue  # one scan has a plain roughness picture
		var mesh := load("res://assets/models/%s/%s_prop.res" % [slug, slug]) as Mesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s) as ORMMaterial3D
			assert_true(m != null and m.ao_enabled, "%s: occlusion on" % slug)
			if m != null:
				assert_true(m.orm_texture != null and m.orm_texture.resource_path.contains("_arm_"), "%s: one picture for all three" % slug)
				assert_true(m.albedo_texture != null and m.normal_enabled and m.normal_texture != null, "%s: still looks like itself" % slug)

# ---------------------------------------------------------------- REDLINE

## The lap's baked picture also knows how much of the sky each spot of road sees, past barriers, houses and bridges.
func test_redline_laps_know_their_open_sky() -> void:
	for f in DirAccess.get_files_at("res://data/redline/worlds"):
		var id := f.get_basename()
		var first := PackedByteArray()
		for hour: String in RedlineTime.ids():
			if SunShadow.hour_of(id, hour) != hour:
				continue
			var img := SunShadow.baked(id, hour).get_image()
			assert_eq(img.detect_alpha() != Image.ALPHA_NONE, true, "%s %s has it" % [id, hour])
			var open := 0
			var shut := 0
			var edge := 0.0
			var middle := 0.0
			var all := PackedByteArray()
			for y in img.get_height():
				for x in range(0, img.get_width(), 8):
					var a := img.get_pixel(x, y).a
					all.append(int(a * 255.0))
					open += int(a > 0.95)
					shut += int(a < 0.7)
					if y == 0 or y == img.get_height() - 1:
						edge += a * 0.5
					elif y == 7 or y == 8:
						middle += a * 0.5
			var cols := img.get_width() / 8.0
			assert_gt(open / float(all.size()), 0.12, "%s: open road stays as it is" % id)
			assert_gt(shut, 10, "%s: closed in somewhere" % id)
			assert_lt(edge / cols, middle / cols - 0.02, "%s: darker beside the barriers" % id)
			if first.is_empty():
				first = all
			assert_true(first == all, "%s: the same at every hour" % id)
