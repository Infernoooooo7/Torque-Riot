extends TestCase
## 0.8.2+: themed maps (owner request). Every map keeps the yard's collision layout (bots, spawns,
## modes unchanged) and brings its own sky, ground, cover, weather and wildlife.

const BUILT: PackedStringArray = ["harbor", "jungle", "winter", "underwater", "galactic", "desert", "volcano", "neon", "sakura", "scrapyard", "neon_bay", "costa_alta", "glacier_pass"]  ## grows as each map lands

func after_each() -> void:
	GreyboxArena.force_dressing = false
	Net.settings = Net.DEFAULT_SETTINGS.duplicate()

func _arena(id: String, dressed: bool = true) -> GreyboxArena:
	GreyboxArena.force_dressing = dressed
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = id
	add_child(a)
	return a

func _collision_signature(a: GreyboxArena) -> Array:
	var sig: Array = []
	for b in a.get_children():
		if b is StaticBody3D and not str(b.name).begins_with("Quay"):  # harbor's quay is outside the walls
			for c in b.get_children():
				if c is CollisionShape3D:
					sig.append([str(b.name), (c as CollisionShape3D).global_position.snapped(Vector3.ONE * 0.01)])
	sig.sort_custom(func(x: Array, y: Array) -> bool: return str(x) < str(y))
	return sig

func test_every_map_keeps_the_collision_layout() -> void:
	var base := _collision_signature(_arena("harbor", false))
	for id in BUILT:
		var a := _arena(id)
		await get_tree().process_frame
		assert_eq(a.theme.id, id)
		assert_eq(_collision_signature(a), base, id + ": same collision as the harbor")
		a.queue_free()

func test_jungle_has_wildlife_and_forest() -> void:
	var a := _arena("jungle")
	await get_tree().process_frame
	for n in ["Macaw0", "Macaw1", "Macaw2", "Toucan0", "Toucan1", "Monkey", "Jaguar", "Trunks", "Canopy", "Ferns"]:
		assert_true(a.find_child(n, true, false) != null, "jungle: " + n)
	assert_true(a.find_child("Ruin", true, false) != null, "cover boxes became temple stones")
	assert_true(a.find_child("Kapok", true, false) != null, "corner pillars became kapok trees")
	var bird := a.find_child("Macaw0", true, false) as Node3D
	var p0 := bird.global_position
	await get_tree().create_timer(0.3).timeout
	assert_gt(bird.global_position.distance_to(p0), 0.05, "the macaws fly")
	var sky := a._env.sky.sky_material as PanoramaSkyMaterial
	assert_true(sky != null and sky.panorama.resource_path.contains("rainforest"), "rainforest sky")
	a.queue_free()

func test_session_uses_the_lobby_map_and_its_shifts() -> void:
	var s := CombatHarness.session(self, {"map": "jungle"})
	assert_eq(s.arena.theme.id, "jungle")
	assert_false(s.shifts.enabled.has("blackout"), "no blackout under a midday canopy")
	s.queue_free()
	var h := CombatHarness.session(self)
	assert_eq(h.arena.theme.id, "harbor", "no setting = the harbor")
	h.queue_free()

func test_lobby_map_picker() -> void:
	assert_eq(Net.host(47834), OK)
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var m := lobby.find_child("Map", true, false) as OptionButton
	m.select(1)
	m.item_selected.emit(1)
	assert_eq(Net.settings["map"], "jungle")
	lobby.queue_free()
	Net.leave("")

func test_winter_is_snow_and_ice_with_snowfall_and_wildlife() -> void:
	var a := _arena("winter")
	await get_tree().process_frame
	for n in ["Pines", "PineSnow", "SnowDrifts", "IcePatches", "Snowfall", "Owl0", "Owl1", "ArcticFox", "Reindeer0", "Reindeer1"]:
		assert_true(a.find_child(n, true, false) != null, "winter: " + n)
	assert_true(a.find_child("IceBlock", true, false) != null, "cover boxes became ice blocks")
	assert_true(a.find_child("SnowPine", true, false) != null, "corner pillars became snowy pines")
	assert_true((a.find_child("Snowfall", true, false) as CPUParticles3D).emitting, "it always snows")
	assert_eq(a.theme.weather_name, "BLIZZARD", "the weather shift is a blizzard")
	assert_lt(a.theme.grip_mult, 1.0, "ice is slippery")
	var owl := a.find_child("Owl0", true, false) as Node3D
	var p0 := owl.global_position
	await get_tree().create_timer(0.3).timeout
	assert_gt(owl.global_position.distance_to(p0), 0.05, "the owls fly")
	var sky := a._env.sky.sky_material as PanoramaSkyMaterial
	assert_true(sky != null and sky.panorama.resource_path.contains("frozen"), "frozen-lake sky")
	a.queue_free()

## Same input (full throttle, then a hard turn) slides wider on ice than on the harbor's asphalt.
func test_ice_slides_more_than_asphalt_through_input() -> void:
	var slip := {}
	for id in ["harbor", "winter"]:
		var s := CombatHarness.session(self, {"map": id})
		var k := CombatHarness.kart(s, Vector3(0, 0.5, 12), 0.0)
		var go := InputFrame.new()
		go.throttle = 1.0
		await CombatHarness.frames(self, s, k, go, 90)
		var turn := InputFrame.new()
		turn.throttle = 1.0
		turn.steer = 1.0
		await CombatHarness.frames(self, s, k, turn, 30)
		var kart := s.combat.kart(k)
		var v := kart.get_velocity()
		var fwd := kart.forward_dir()
		slip[id] = Vector2(v.x, v.z).length() - absf(Vector2(v.x, v.z).dot(Vector2(fwd.x, fwd.z).normalized()))
		assert_near(kart.grip_mult, s.arena.theme.grip_mult, 0.001, id + ": map grip applied")
		s.queue_free()
		await get_tree().process_frame
	assert_gt(float(slip["winter"]), float(slip["harbor"]), "ice slides more (lateral slip %s)" % str(slip))

func test_pickers_list_only_built_maps() -> void:
	var names: Array = []
	for id in GreyboxArena.MAPS:
		var th := GreyboxArena.load_theme(id)
		assert_eq(th.id, id, id + " has its own theme file")
		names.append(th.display_name)
	for n in names:
		assert_eq(names.count(n), 1, "no duplicate map names in the picker: " + str(n))

func test_underwater_is_a_bubble_in_the_ocean_with_sea_life() -> void:
	var a := _arena("underwater")
	await get_tree().process_frame
	for n in ["Bubble", "Kelp", "Reef", "FishSchool0", "FishSchool1", "FishSchool2", "Shark0", "Shark1", "MantaRay",
			"SeaTurtle", "RisingBubbles", "Caustics"]:
		assert_true(a.find_child(n, true, false) != null, "underwater: " + n)
	assert_true(a.find_child("CoralHead", true, false) != null, "cover boxes became coral heads")
	assert_true(a.find_child("CoralSpire", true, false) != null, "corner pillars became coral spires")
	var bubble := a.find_child("Bubble", true, false) as MeshInstance3D
	var r := (bubble.mesh as SphereMesh).radius * bubble.scale.x
	var half := a.tiles * a.tile_size * 0.5
	assert_gt(r, half * sqrt(2.0), "the bubble covers the whole arena, corners included")
	var shark := a.find_child("Shark0", true, false) as Node3D
	var p0 := shark.global_position
	await get_tree().create_timer(0.3).timeout
	assert_gt(shark.global_position.distance_to(p0), 0.05, "sharks swim")
	assert_gt(Vector2(shark.global_position.x, shark.global_position.z).length(), r, "sharks stay outside the bubble")
	var sky := a._env.sky.sky_material as ShaderMaterial
	assert_true(sky != null and sky.shader.resource_path.contains("underwater_sky"), "deep-sea sky shader")
	a.queue_free()

func test_galactic_is_a_moon_base_under_the_cosmos() -> void:
	var a := _arena("galactic")
	await get_tree().process_frame
	for n in ["Asteroids", "Station", "Satellite", "Comet", "Craters", "Rocks"]:
		assert_true(a.find_child(n, true, false) != null, "galactic: " + n)
	assert_true(a.find_child("Crystal", true, false) != null, "cover boxes became crystal clusters")
	assert_true(a.find_child("Pylon", true, false) != null, "corner pillars became energy pylons")
	var belt := a.find_child("Asteroids", true, false) as Node3D
	var r0 := belt.global_rotation.y
	await get_tree().create_timer(0.3).timeout
	assert_ne(belt.global_rotation.y, r0, "the asteroid belt turns")
	var sky := a._env.sky.sky_material as ShaderMaterial
	assert_true(sky != null and sky.shader.resource_path.contains("space_sky"), "space sky shader")
	assert_eq(a.theme.weather_name, "METEOR SHOWER")
	a.queue_free()

func test_sky_is_not_hidden_by_fog() -> void:
	for id in BUILT:
		if id == "harbor":
			continue
		var a := _arena(id, false)
		await get_tree().process_frame
		assert_lt(a._env.fog_sky_affect, 0.6, id + ": the sky shows through the fog")
		a.queue_free()

func test_desert_has_dunes_sandstorm_and_wildlife() -> void:
	var a := _arena("desert")
	await get_tree().process_frame
	for n in ["Dunes", "Cacti", "BlowingSand", "Tumbleweed0", "Tumbleweed1", "Vulture0", "Vulture1", "Camel0", "Camel1", "Lizard"]:
		assert_true(a.find_child(n, true, false) != null, "desert: " + n)
	assert_true(a.find_child("Hoodoo", true, false) != null, "cover boxes became sandstone hoodoos")
	assert_true(a.find_child("Saguaro", true, false) != null, "corner pillars became giant cacti")
	assert_true((a.find_child("BlowingSand", true, false) as CPUParticles3D).emitting, "sand always drifts")
	assert_eq(a.theme.weather_name, "SANDSTORM")
	var weed := a.find_child("Tumbleweed0", true, false) as Node3D
	var p0 := weed.global_position
	await get_tree().create_timer(0.3).timeout
	assert_gt(weed.global_position.distance_to(p0), 0.05, "tumbleweeds roll")
	var sky := a._env.sky.sky_material as PanoramaSkyMaterial
	assert_true(sky != null and sky.panorama.resource_path.contains("goegap"), "desert sky")
	a.queue_free()

func test_sandstorm_thickens_the_air() -> void:
	var s := CombatHarness.session(self, {"map": "desert"})
	var clear := s.arena.fog_density()
	s.shifts.apply_event("shift_start", ["rain", 10.0, []])
	assert_gt(s.arena.fog_density(), clear * 2.0, "a sandstorm cuts visibility")
	s.shifts.apply_event("shift_end", ["rain"])
	assert_near(s.arena.fog_density(), clear, 0.0001, "and clears afterwards")
	s.queue_free()

## Scenery scattered "outside the walls" must really be outside the square yard, corners included
## (a circular ring dips inside the walls on the diagonals; cars would drive through trees).
func test_outside_scenery_stays_outside_the_walls() -> void:
	var outside := ["Trunks", "Canopy", "Pines", "PineSnow", "Kelp", "Reef", "Craters", "Rocks", "Dunes", "Cacti", "Mesas", "VolcanoRocks", "Skyline", "SakuraTrees", "Blossoms", "Bamboo", "ScrapHeaps", "TyrePiles"]
	for id in BUILT:
		var a := _arena(id)
		await get_tree().process_frame
		var half := a.tiles * a.tile_size * 0.5
		for n in outside:
			var mmi := a.find_child(n, true, false) as MultiMeshInstance3D
			if mmi == null:
				continue
			var worst := INF
			for t: Transform3D in mmi.get_meta("xforms"):
				var o := t.origin
				worst = minf(worst, maxf(absf(o.x), absf(o.z)))
			assert_gt(worst, half + 1.0, "%s/%s: nothing inside the walls (closest %.1f m from centre)" % [id, n, worst])
		a.queue_free()

## Ground animals circling the yard must clear its corners too (a circle of radius half + x cuts them).
func test_ground_animals_circle_outside_the_corners() -> void:
	for spec in [["jungle", "Jaguar"], ["winter", "ArcticFox"], ["desert", "Tumbleweed0"], ["desert", "Tumbleweed1"], ["desert", "Camel0"], ["scrapyard", "Dog"]]:
		var a := _arena(spec[0])
		await get_tree().process_frame
		var n := a.find_child(spec[1], true, false) as Node3D
		var pivot := n.get_parent() as Node3D
		var r := Vector2(n.position.x, n.position.z).length() - Vector2(pivot.position.x, pivot.position.z).length()
		assert_gt(r, a.tiles * a.tile_size * 0.5 * sqrt(2.0) + 1.0, "%s: %s circle clears the corners (r %.1f)" % [spec[0], spec[1], r])
		a.queue_free()

## "Random" in the map pickers: every peer resolves it the same way from the match seed, and over
## several matches different maps come up.
func test_random_map_is_seeded_and_varied() -> void:
	assert_eq(GreyboxArena.resolve_map("random", 5), GreyboxArena.resolve_map("random", 5), "same seed, same map on every peer")
	assert_eq(GreyboxArena.resolve_map("jungle", 5), "jungle", "a named map stays itself")
	var seen := {}
	for sd in 40:
		var m := GreyboxArena.resolve_map("random", sd * 7919)
		assert_true(GreyboxArena.MAPS.has(m), "a real map: " + m)
		seen[m] = true
	assert_gt(float(seen.size()), 3.0, "varied (%s)" % str(seen.keys()))
	var s := CombatHarness.session(self, {"map": "random", "seed": 77})
	assert_eq(s.arena.theme.id, GreyboxArena.resolve_map("random", 77), "the session plays the resolved map")
	s.queue_free()

func test_volcano_has_lava_ash_and_an_erupting_cone() -> void:
	var a := _arena("volcano")
	await get_tree().process_frame
	for n in ["LavaMoat", "Volcano", "VolcanoRocks", "AshFall", "Embers", "LavaVeins", "LavaBombs"]:
		assert_true(a.find_child(n, true, false) != null, "volcano: " + n)
	assert_true(a.find_child("Basalt", true, false) != null, "cover boxes became basalt columns")
	assert_true(a.find_child("Vent", true, false) != null, "corner pillars became smoking vents")
	assert_true((a.find_child("AshFall", true, false) as CPUParticles3D).emitting, "ash always falls")
	assert_eq(a.theme.weather_name, "ASHFALL")
	var moat := a.find_child("LavaMoat", true, false) as MeshInstance3D
	var half := a.tiles * a.tile_size * 0.5
	assert_gt((moat.mesh as TorusMesh).inner_radius, half * sqrt(2.0), "the lava moat runs outside the corners")
	assert_true(a._env.sky.sky_material is ShaderMaterial and (a._env.sky.sky_material as ShaderMaterial).shader.resource_path.contains("volcano_sky"), "volcanic sky")
	a.queue_free()

func test_neon_city_rooftop_with_skyline_rain_and_power_cut() -> void:
	var a := _arena("neon")
	await get_tree().process_frame
	for n in ["Skyline*", "Buildings*", "TallSigns*", "Boards*", "Hologram0", "Searchlights", "Drone0", "Drone1", "CityRain", "WallNeon"]:
		assert_true(a.find_child(n, true, false) != null, "neon: " + n)
	assert_true(a.find_child("HVAC", true, false) != null, "cover boxes became rooftop AC units")
	assert_true(a.find_child("Antenna", true, false) != null, "corner pillars became antenna masts")
	assert_true((a.find_child("CityRain", true, false) as CPUParticles3D).emitting, "it always drizzles")
	assert_eq(a.theme.weather_name, "DOWNPOUR")
	assert_eq(a.theme.shift_label("blackout"), "POWER CUT")
	# 0.12.0: strips are merged into one mesh per wall body; the neon colour is a surface material.
	var neon := ((a.find_child("WallNeon", true, false) as MeshInstance3D).mesh as ArrayMesh).surface_get_material(0) as StandardMaterial3D
	var lit := neon.emission_energy_multiplier
	a.set_floodlights(false)
	assert_lt(neon.emission_energy_multiplier, lit * 0.5, "power cut: the neon goes dark")
	a.set_floodlights(true)
	assert_near(neon.emission_energy_multiplier, lit, 0.001, "and comes back")
	var sky := a._env.sky.sky_material as ShaderMaterial  # 2.1: REDLINE's night, in this city's colours
	assert_true(sky != null and sky.shader.resource_path.ends_with("redline/sky_night.gdshader"), "night city sky")
	a.queue_free()

## Mobile maxing (0.10.0): every map gets a reflection probe (rendered once at load, box-projected over
## the yard) so car paint and glossy floors reflect the arena, not just the sky. HIGH/ULTRA only.
func test_every_map_has_a_preset_driven_reflection_probe() -> void:
	for id in BUILT:
		var a := _arena(id)
		await get_tree().process_frame
		assert_true(a.probe != null, id + ": reflection probe")
		assert_eq(a.probe.update_mode, ReflectionProbe.UPDATE_ONCE, id + ": rendered once (no per-frame cost)")
		a._on_graphics(GraphicsSettings.PRESETS.find("LOW"))
		assert_false(a.probe.visible, id + ": off on LOW")
		a._on_graphics(GraphicsSettings.PRESETS.find("ULTRA"))
		assert_true(a.probe.visible, id + ": on on ULTRA")
		a.queue_free()

## Mobile: ambient particles (snow, ash, sand, rain, bubbles) follow the preset's particle scale.
func test_ambient_particles_follow_the_preset() -> void:
	var counts := {}
	for preset in ["LOW", "ULTRA"]:
		GraphicsSettings.preset_name = preset
		GraphicsSettings.apply()
		var a := _arena("winter")
		await get_tree().process_frame
		counts[preset] = (a.find_child("Snowfall", true, false) as CPUParticles3D).amount
		a.queue_free()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()
	assert_lt(float(counts["LOW"]), float(counts["ULTRA"]) * 0.5, "LOW snows far less than ULTRA (%s)" % str(counts))

## Mobile: big additive layers (jungle light shafts, underwater caustics, neon searchlights) are fake
## volumetrics and follow the preset's light_cones switch (overdraw on low-end phones).
func test_fake_volumetrics_follow_the_preset() -> void:
	for spec in [["jungle", "LightShafts"], ["underwater", "Caustics"], ["neon", "Searchlights"]]:
		var a := _arena(spec[0])
		await get_tree().process_frame
		var low := GraphicsSettings.PRESETS.find("LOW")
		a._on_graphics(low)
		var n := a.find_child(spec[1], true, false) as Node3D
		var shown := false
		for g in [n] + n.find_children("*", "GeometryInstance3D", true, false):
			shown = shown or (g as Node3D).is_visible_in_tree() and g is GeometryInstance3D
		assert_eq(shown, low.light_cones, "%s/%s follows light_cones on LOW" % spec)
		a._on_graphics(GraphicsSettings.PRESETS.find("ULTRA"))
		shown = false
		for g in [n] + n.find_children("*", "GeometryInstance3D", true, false):
			shown = shown or (g as Node3D).is_visible_in_tree() and g is GeometryInstance3D
		assert_true(shown, "%s/%s on ULTRA" % spec)
		a.queue_free()

func test_sakura_temple_has_blossoms_pagodas_koi_and_cranes() -> void:
	var a := _arena("sakura")
	await get_tree().process_frame
	for n in ["SakuraTrees", "Blossoms", "Bamboo", "Petals", "KoiPond", "Koi0", "Koi1", "Crane0", "Crane1", "Torii", "Lanterns"]:
		assert_true(a.find_child(n, true, false) != null, "sakura: " + n)
	assert_true(a.find_child("Shrine", true, false) != null, "cover boxes became shrine pavilions")
	assert_true(a.find_child("Pagoda", true, false) != null, "corner pillars became pagodas")
	assert_true((a.find_child("Petals", true, false) as CPUParticles3D).emitting, "petals always fall")
	assert_eq(a.theme.weather_name, "SPRING SHOWER")
	var crane := a.find_child("Crane0", true, false) as Node3D
	var p0 := crane.global_position
	await get_tree().create_timer(0.3).timeout
	assert_gt(crane.global_position.distance_to(p0), 0.05, "the cranes fly")
	var sky := a._env.sky.sky_material as PanoramaSkyMaterial
	assert_true(sky != null and sky.panorama.resource_path.contains("chinese_garden"), "garden sky")
	a.queue_free()

func test_scrapyard_has_scrap_heaps_a_magnet_crane_and_fires() -> void:
	var a := _arena("scrapyard")
	await get_tree().process_frame
	for n in ["ScrapHeaps", "TyrePiles", "MagnetCrane", "HeldWreck", "BarrelFires", "Crow0", "Crow1", "Dog"]:
		assert_true(a.find_child(n, true, false) != null, "scrapyard: " + n)
	assert_true(a.find_child("CrushedStack", true, false) != null, "cover boxes became crushed-car stacks")
	assert_true(a.find_child("MagnetTower", true, false) != null, "corner pillars became magnet towers")
	assert_eq(a.theme.drop_name, "CAR DROP")
	var arm := a.find_child("MagnetCrane", true, false) as Node3D
	var r0 := arm.rotation.y
	await get_tree().create_timer(0.4).timeout
	assert_ne(arm.rotation.y, r0, "the crane swings its wreck")
	var sky := a._env.sky.sky_material as PanoramaSkyMaterial
	assert_true(sky != null and sky.panorama.resource_path.contains("industrial_sunset"), "industrial sunset sky")
	a.queue_free()
