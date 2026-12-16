extends TestCase
## 1.0.7: what each circuit asks the GPU for on the MEDIUM preset stays inside a budget (a static
## estimate: every visible surface counted as a draw, LOD0 triangles; see RenderBudget). Real
## per-frame numbers come from the benchmark; this catches content that quietly piles up. Also: the
## roof turret's mount is one mesh (it was 8), the harbor skyline one mesh (22) and its aviation
## lights three blinking groups (22).

const VENUE_DRAWS_MEDIUM := 230
const VENUE_TRIS_MEDIUM := 280000
const CAR_DRAWS := 32  ## a car with its turret and gun
const TURRET_DRAWS := 6
const CIRCUITS := [["riot_ring", "harbor"], ["canopy_run", "jungle"], ["dune_sprint", "desert"], ["neon_hook", "neon"],
	["frost_run", "winter"], ["ember_speedway", "volcano"], ["petal_esses", "sakura"], ["scrap_alley", "scrapyard"],
	["orbit_ring", "galactic"], ["reef_run", "underwater"], ["riot_ring_reverse", "neon"], ["dune_sprint_reverse", "harbor"],
	["dock_hairpins", "harbor"], ["jungle_switchback", "jungle"], ["glacier_sweep", "winter"], ["crater_rim", "volcano"]]

func _init() -> void:
	timeout_s = 600.0

func before_each() -> void:
	GreyboxArena.force_dressing = true  # dressed like on a phone
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func after_each() -> void:
	GreyboxArena.force_dressing = false

func test_turret_mount_is_one_mesh() -> void:
	var t := Turret.new()
	add_child(t)
	await get_tree().process_frame
	var e: Dictionary = RenderBudget.estimate(t)
	assert_lt(float(e["draws"]), TURRET_DRAWS + 0.5, "turret with the pistol: %d draws" % e["draws"])
	t.queue_free()

func test_harbor_backdrop_is_batched() -> void:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(a)
	await get_tree().process_frame
	var sky := a.find_child("HarborSkyline", true, false) as MeshInstance3D
	assert_true(sky != null, "the skyline is one mesh")
	var lights := a.find_children("AviationLights*", "MultiMeshInstance3D", true, false)
	assert_eq(lights.size(), 3, "aviation lights in three blinking groups")
	var n := 0
	for g: MultiMeshInstance3D in lights:
		n += g.multimesh.instance_count
	assert_eq(n, 22, "one light per building")
	a.queue_free()

func test_every_circuit_fits_the_medium_budget() -> void:
	for p: Array in CIRCUITS:
		var t := RaceTrack.new()
		t.track_def = load("res://data/tracks/%s.tres" % p[0])
		t.theme_id = p[1]
		add_child(t)
		await get_tree().process_frame
		var e: Dictionary = RenderBudget.estimate(t)
		assert_lt(float(e["draws"]), VENUE_DRAWS_MEDIUM + 0.5, "%s (%s): %d draws" % [p[0], p[1], e["draws"]])
		assert_lt(float(e["tris"]), VENUE_TRIS_MEDIUM + 0.5, "%s (%s): %d triangles" % [p[0], p[1], e["tris"]])
		t.queue_free()
		await get_tree().process_frame

func test_a_car_with_its_gun_fits() -> void:
	for car in Prefs.GARAGE.CARS.count():
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": car, "paint": 1}, 0)
		await get_tree().process_frame
		var e: Dictionary = RenderBudget.estimate(v)
		assert_lt(float(e["draws"]), CAR_DRAWS + 0.5, "%s: %d draws" % [Prefs.GARAGE.CARS.ids[car], e["draws"]])
		v.queue_free()
