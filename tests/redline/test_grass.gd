extends TestCase
## 2.3: real blades of grass beside the roads through open country. Beside, not on; standing on the ground,
## not over it; and never on the LOW preset.

const WORLDS := {"sakura_heights": 5000, "costa_alta": 3000, "glacier_pass": 400, "red_mesa": 800}
const SUNK := 0.3  ## m: the lowest blades; a triangle of ground may cut a corner by that much

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func test_grass_stands_beside_the_road() -> void:
	GreyboxArena.force_dressing = true
	for id: String in WORLDS:
		var t := RedlineTrack.new()
		t.track_def = load("res://data/redline/tracks/%s.tres" % id)
		add_child(t)
		await physics_frames(1)
		var w := t.world as RedlineOpenWorld
		var here := t.find_children("Grass_*", "MultiMeshInstance3D", true, false)
		var count := 0
		var inside := 0
		var floating := 0
		var verges: Array[TriangleMesh] = []
		for v: MeshInstance3D in t.find_children("Verge*", "MeshInstance3D", true, false):
			verges.append(v.mesh.generate_triangle_mesh())
		for g: MultiMeshInstance3D in here:
			for p: Vector3 in g.get_meta(&"spots"):
				count += 1
				inside += 1 if w.gap(p, 30.0) < RedlineOpenWorld.GRASS_CLEAR + RedlineOpenWorld.CLUMP.x * 0.5 - 0.15 else 0  # its nearest blade
				if count % 9 == 0:  # against what is really drawn there
					var top := w.ground.at(p.x, p.z)
					for v in verges:
						var hit := v.intersect_ray(p + Vector3(0.07, 30.0, 0.05), Vector3.DOWN)  # not down the seam between two pieces
						if not hit.is_empty():
							top = maxf(top, (hit["position"] as Vector3).y)
					floating += 1 if p.y > top + SUNK else 0
		print("  %s: %d clumps of grass in %d pieces, %d in the road, %d in the air" % [id, count, here.size(), inside, floating])
		assert_gt(count, WORLDS[id], id)
		assert_eq(inside, 0, "%s: none on the road or through the barrier" % id)
		assert_eq(floating, 0, "%s: none in the air" % id)
		GraphicsSettings.preset_name = "LOW"
		GraphicsSettings.apply()
		assert_false(here[0].visible, "%s: not on LOW" % id)
		GraphicsSettings.preset_name = "MEDIUM"
		GraphicsSettings.apply()
		assert_true(here[0].visible, id)
		t.queue_free()
		await physics_frames(1)

## Every world must go when its track goes, or the phone fills up race by race.
func test_no_world_stays_behind() -> void:
	GreyboxArena.force_dressing = true
	for d in Redline.tracks():
		if d.points3.is_empty():
			continue
		var t := RedlineTrack.new()
		t.track_def = d
		add_child(t)
		await physics_frames(1)
		var left: WeakRef = weakref(t.world)
		t.queue_free()
		await physics_frames(2)
		assert_true(left.get_ref() == null, "%s is still in memory" % d.id)
