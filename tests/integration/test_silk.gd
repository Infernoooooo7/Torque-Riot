extends TestCase
## 2.2 (owner: "the graphics in riot is kinda shiny asf and weird, make it smooth and silkier like
## redline"): satin surfaces, dry ground that is matte, water that glows instead of mirroring.

const DRY := 0.5  ## a night yard in clear weather is damp at most
const ROUGH := 0.45
const METAL := 0.5

func test_nothing_solid_in_a_yard_is_a_mirror() -> void:
	GreyboxArena.force_dressing = true
	for id: String in ["scrapyard", "sakura", "galactic", "volcano", "desert"]:
		var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
		a.theme_id = id
		add_child(a)
		for m: StandardMaterial3D in _solid(a):
			assert_true(m.roughness >= ROUGH and m.metallic <= METAL, "%s: rough %.2f metal %.2f" % [id, m.roughness, m.metallic])
		a.queue_free()
		await get_tree().process_frame
	GreyboxArena.force_dressing = false

func test_clear_weather_leaves_the_ground_damp_at_most() -> void:
	for f in DirAccess.get_files_at("res://data/maps"):
		var look := load("res://data/maps/" + f.trim_suffix(".remap")) as RedlineWorldLook
		if look != null:
			assert_true(look.base_wetness <= DRY, "%s: %.2f" % [look.id, look.base_wetness])

## Opaque materials of boxes the play runs into: walls, cover, ramps.
func _solid(a: GreyboxArena) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for kind: String in ["Container", "Wall", "Ramp", "FloodPole"]:
		for b in ThemeKit.bodies(a, kind):
			for n: Node in b.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi.mesh == null or not mi.visible:
					continue
				for i in mi.mesh.get_surface_count():
					var m := mi.get_active_material(i) as StandardMaterial3D
					if m != null and not m.emission_enabled:
						out.append(m)
	return out
