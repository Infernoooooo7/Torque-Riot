extends TestCase
## 2.8: RIOT's cover is sculpted (CoverKit). Each piece is one draw, a map's pieces share one material,
## and what is seen stays on the box that is hit.

const PIECES := {"desert": "Hoodoo", "volcano": "Basalt", "galactic": "Crystal", "underwater": "CoralHead", "jungle": "Ruin",
	"winter": "IceBlock", "sakura": "Shrine", "scrapyard": "CrushedStack"}
const MAX_TRIS := 4600
const PAST_SIDES := 0.5  ## m a roof or a coral may reach past its box
const PAST_TOP := 0.95
const SHORT := 0.45  ## m the sides may fall short of the box

func _init() -> void:
	timeout_s = 240.0

func before_each() -> void:
	GreyboxArena.force_dressing = true

func after_each() -> void:
	GreyboxArena.force_dressing = false

func test_cover_is_one_draw_a_piece_and_fits_its_box() -> void:
	for id: String in PIECES:
		var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
		a.theme_id = id
		add_child(a)
		await get_tree().process_frame
		var mats := {}
		var bodies := ThemeKit.bodies(a, "Container")
		assert_gt(float(bodies.size()), 5.0, "%s has cover" % id)
		for b: StaticBody3D in bodies:
			var mi := b.find_child(PIECES[id], true, false) as MeshInstance3D
			assert_true(mi != null, "%s: %s" % [id, PIECES[id]])
			if mi == null:
				break
			assert_eq(mi.mesh.get_surface_count(), 1, "%s: one draw" % id)
			mats[mi.get_active_material(0)] = true
			var arr := mi.mesh.surface_get_arrays(0)
			var tris := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			assert_lt(float(tris), MAX_TRIS + 0.5, "%s: %d triangles" % [id, tris])
			var size := (b.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).shape.size as Vector3
			var box := mi.mesh.get_aabb()
			for k: int in [0, 2]:
				assert_lt(maxf(box.end[k], -box.position[k]), size[k] * 0.5 + PAST_SIDES, "%s: reaches past its box" % id)
				assert_gt(minf(box.end[k], -box.position[k]), size[k] * 0.5 - SHORT, "%s: smaller than its box" % id)
			assert_lt(box.end.y, size.y * 0.5 + PAST_TOP, "%s: too tall" % id)
			assert_lt(box.position.y, -size.y * 0.5 + 0.1, "%s: floats" % id)
		assert_eq(mats.size(), 1, "%s: one material" % id)
		a.queue_free()
		await get_tree().process_frame

## A skin wound the wrong way round is invisible from outside.
func test_faces_look_outward() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var kit := CoverKit.new(rng, "dark_rock_02")
	for sculpt: Callable in [kit.hoodoo, kit.basalt, kit.crystals, kit.coral, kit.ruin, kit.ice, kit.shrine, kit.crushed]:
		sculpt.call(Vector3(6.1, 2.6, 2.44), false)
		var arr := kit._commit().surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var agree := 0.0
		var outward := 0.0
		var area := 0.0
		for t in range(0, idx.size(), 3):
			var f := (v[idx[t + 2]] - v[idx[t]]).cross(v[idx[t + 1]] - v[idx[t]]) * 0.5
			var w := f.length()
			area += w
			agree += w * signf(f.dot(n[idx[t]] + n[idx[t + 1]] + n[idx[t + 2]]))
			outward += f.dot(((v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0) * Vector3(0.4, 1.0, 1.0))
		assert_gt(agree / area, 0.97, "%s: normals follow the winding" % sculpt.get_method())
		assert_gt(outward, 0.0, "%s: faces outward" % sculpt.get_method())
