extends TestCase
## 2.1 (owner: "Add the graphics of maps ... which are in redline to riot"): Neon Bay, Costa Alta and
## Glacier Pass as RIOT maps, built by REDLINE's own world builders round the same yard (and round
## every circuit), with REDLINE's skies, wet ground and light.

const CITY: Array[String] = ["neon_bay", "costa_alta", "glacier_pass", "crown_city"]
const DRAWS_MEDIUM := 230
const TRIS_MEDIUM := 280000

func _init() -> void:
	timeout_s = 400.0

func before_each() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func after_each() -> void:
	GreyboxArena.force_dressing = false
	Net.settings = Net.DEFAULT_SETTINGS.duplicate()

func _arena(id: String) -> GreyboxArena:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = id
	add_child(a)
	return a

func _count(a: Node, prefix: String) -> int:
	var n := 0
	for m in a.find_children(prefix + "*", "MultiMeshInstance3D", true, false):
		n += (m as MultiMeshInstance3D).multimesh.instance_count
	return n

func test_the_three_redline_places_are_riot_maps() -> void:
	for id in CITY:
		assert_true(GreyboxArena.MAPS.has(id), id + " is in the map list")
		var look := GreyboxArena.load_theme(id) as RedlineWorldLook
		assert_true(look != null, id + " carries a REDLINE look")
		if look == null:
			continue
		var race: RedlineWorldLook = load("res://data/redline/worlds/%s.tres" % id)
		assert_eq(look.sun_rotation_deg, race.sun_rotation_deg, id + ": the same sun as in REDLINE")
		assert_eq(look.fog_color, race.fog_color, id + ": the same air")
		assert_gt(look.shifts.size(), 1, id + " has shifts")

func test_neon_bay_is_a_street_of_real_towers() -> void:
	var a := _arena("neon_bay")
	await get_tree().process_frame
	assert_gt(_count(a, "Buildings"), 150, "towers all round")
	assert_gt(_count(a, "Relief"), 200, "ledges, balconies, awnings on the fronts")
	assert_gt(_count(a, "TallSigns"), 15, "neon signs with words on them")
	assert_gt(_count(a, "Boards"), 20, "lit boards")
	for n: String in ["Water", "WheelRim", "Hologram0", "Highway", "Traffic"]:
		assert_true(a.find_child(n, true, false) != null, "Neon Bay: " + n)
	var sky := a._env.sky.sky_material as ShaderMaterial
	assert_true(sky != null and sky.shader.resource_path.contains("redline/sky_night"), "REDLINE's night sky")
	a.queue_free()

func test_costa_alta_has_the_village_and_the_sea() -> void:
	var a := _arena("costa_alta")
	await get_tree().process_frame
	assert_gt(_count(a, "Houses"), 60, "white houses")
	assert_gt(_count(a, "Roofs"), 25, "tiled roofs")
	assert_gt(_count(a, "Trees_"), 120, "cypress, olive and pine")
	assert_gt(_count(a, "Boats"), 10, "sails out at sea")
	for n: String in ["Sea", "Church", "Lighthouse", "Balloon0"]:
		assert_true(a.find_child(n, true, false) != null, "Costa Alta: " + n)
	a.queue_free()

func test_glacier_pass_has_firs_chalets_and_peaks() -> void:
	var a := _arena("glacier_pass")
	await get_tree().process_frame
	assert_gt(_count(a, "Trees_fir"), 200, "fir woods")
	assert_gt(_count(a, "Chalets"), 6, "chalets")
	for n: String in ["Lake", "Cableway", "Gondola0"]:
		assert_true(a.find_child(n, true, false) != null, "Glacier Pass: " + n)
	assert_gt(a.find_children("Mountains*", "MeshInstance3D", true, false).size(), 5, "peaks round the pass")
	a.queue_free()

## Nothing of the scenery may stand inside the walls: the collision is the yard's, so a car would drive through it.
func test_scenery_stays_outside_the_walls() -> void:
	for id in CITY:
		var a := _arena(id)
		await get_tree().process_frame
		var half := a.tiles * a.tile_size * 0.5
		var world := a.find_child("World", false, false)
		assert_true(world != null, id + ": built by a REDLINE world")
		if world == null:
			continue
		for m: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D", true, false):
			var kind := str(m.name)
			if not (kind.begins_with("Buildings") or kind.begins_with("Houses") or kind.begins_with("Chalets") or kind.begins_with("Trees")):
				continue
			var worst := INF
			for p: Vector3 in m.get_meta(&"spots", PackedVector3Array()):
				worst = minf(worst, maxf(absf(p.x), absf(p.z)))
			assert_gt(worst, half + 1.0, "%s/%s starts %.1f m from the centre" % [id, kind, worst])
		a.queue_free()

func test_rain_wets_the_ground_and_it_dries_to_the_maps_own_wetness() -> void:
	for id in CITY:
		var a := _arena(id)
		await get_tree().process_frame
		var look := a.theme as RedlineWorldLook
		assert_true(a._floor_mat != null and a._floor_mat.shader.resource_path.contains("redline/yard"), id + ": the ground shader")
		assert_near(float(a._floor_mat.get_shader_parameter("wetness")), look.base_wetness, 0.001, id + ": clear weather")
		a.set_rain(true, 0.95)
		assert_near(float(a._floor_mat.get_shader_parameter("wetness")), 0.95, 0.001, id + ": rain")
		a.set_rain(false, 0.0)
		assert_near(float(a._floor_mat.get_shader_parameter("wetness")), look.base_wetness, 0.001, id + ": dry again")
		a.queue_free()

func test_a_power_cut_puts_the_city_out() -> void:
	var a := _arena("neon_bay")
	await get_tree().process_frame
	var b := a.find_children("Buildings*", "MultiMeshInstance3D", true, false)[0] as MultiMeshInstance3D
	var facade := b.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	var full := float(facade.get_shader_parameter("window_gain"))
	a.set_floodlights(false)
	assert_lt(float(facade.get_shader_parameter("window_gain")), full * 0.3, "windows go dark")
	assert_lt(float(a._floor_mat.get_shader_parameter("lamp_gain")), 0.5, "and so does their light on the street")
	a.set_floodlights(true)
	assert_near(float(facade.get_shader_parameter("window_gain")), full, 0.001, "power back")
	a.queue_free()

func test_the_city_leaves_nothing_behind() -> void:
	var a := _arena("neon_bay")
	await get_tree().process_frame
	assert_gt((RedlineMaterials.mirrored[&"mirror_side"] as Vector4).w, 0.0, "the cars' paint mirrors the street")
	a.set_floodlights(false)
	a.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(RedlineMaterials.mirrored[&"mirror_side"], Vector4.ZERO, "and stops when the map is gone")
	assert_near(float(RedlineKit.material().get_shader_parameter("glow_gain")), 1.0, 0.001, "shared props glow normally again")

func test_yards_and_circuits_fit_the_medium_budget() -> void:
	for id in CITY:
		var a := _arena(id)
		await get_tree().process_frame
		var e: Dictionary = RenderBudget.estimate(a)
		assert_lt(float(e["draws"]), DRAWS_MEDIUM + 0.5, "%s yard: %d draws" % [id, e["draws"]])
		assert_lt(float(e["tris"]), TRIS_MEDIUM + 0.5, "%s yard: %d triangles" % [id, e["tris"]])
		a.queue_free()
		await get_tree().process_frame
		for circuit: String in ["riot_ring", "dock_hairpins"]:
			var t := RaceTrack.new()
			t.track_def = load("res://data/tracks/%s.tres" % circuit)
			t.theme_id = id
			add_child(t)
			await get_tree().process_frame
			e = RenderBudget.estimate(t)
			assert_lt(float(e["draws"]), DRAWS_MEDIUM + 0.5, "%s on %s: %d draws" % [id, circuit, e["draws"]])
			assert_lt(float(e["tris"]), TRIS_MEDIUM + 0.5, "%s on %s: %d triangles" % [id, circuit, e["tris"]])
			t.queue_free()
			await get_tree().process_frame

## Houses and towers line the road on a circuit, but none stands on it.
func test_on_a_circuit_the_city_stands_beside_the_road() -> void:
	for id in CITY:
		var t := RaceTrack.new()
		t.track_def = load("res://data/tracks/riot_ring.tres")
		t.theme_id = id
		add_child(t)
		await get_tree().process_frame
		var wall := t.track_def.road_width * 0.5 + t.track_def.runoff
		var near := 0
		for m: MultiMeshInstance3D in t.find_child("World", false, false).find_children("*", "MultiMeshInstance3D", true, false):
			var kind := str(m.name)
			if not (kind.begins_with("Buildings") or kind.begins_with("Houses") or kind.begins_with("Chalets") or kind.begins_with("Trees")):
				continue
			for spot: Vector3 in m.get_meta(&"spots", PackedVector3Array()):
				var p := Vector3(spot.x, 0.0, spot.z)
				var d := t.path.positions[t.path.closest(p)].distance_to(p) - wall
				assert_gt(d, 0.5, "%s: %s on the road" % [id, kind])
				if d < 30.0:
					near += 1
		assert_gt(near, 15, id + ": scenery close to the road")
		t.queue_free()
		await get_tree().process_frame
