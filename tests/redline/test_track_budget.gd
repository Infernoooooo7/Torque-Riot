extends TestCase
## REDLINE tracks: what a phone has to draw (docs/redline/CONTRACT.md: 220 draws, 450k triangles in view
## on MEDIUM, cars excluded) and how long a track takes to build, dressed and bare.

const MAX_DRAWS := 220
const MAX_TRIS := 450000
const BUILD_MS := 4000.0
const BARE_MS := 1200.0
const EVERY := 60.0  ## m between the points looked at
const HALF_FOV := 58.0  ## deg: half the horizontal field at full nitro, plus a little

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func _circuits() -> Array[RedlineTrackDef]:
	return Redline.tracks().filter(func(d: RedlineTrackDef) -> bool: return not d.points3.is_empty())

func _make(d: RedlineTrackDef, dressed: bool, time: String = RedlineTime.OWN) -> RedlineTrack:
	GreyboxArena.force_dressing = dressed
	var t := RedlineTrack.new()
	t.track_def = d
	t.time = time
	add_child(t)
	return t

## Is any of this node in front of the camera? (Its bounding sphere against the horizontal field.)
static func in_view(g: GeometryInstance3D, eye: Vector3, dir: Vector3) -> bool:
	var box := g.global_transform * (g as MeshInstance3D).mesh.get_aabb() if g is MeshInstance3D else AABB(g.global_position, Vector3.ZERO).grow(RedlineWorld.CELL * 0.6)
	if g.custom_aabb.has_volume():
		box = g.global_transform * g.custom_aabb  # it says itself how big it is
	var r := box.size.length() * 0.5
	var to := box.get_center() - eye
	var flat := Vector2(to.x, to.z)
	if flat.length() <= r:
		return true
	var off := absf(flat.angle_to(Vector2(dir.x, dir.z)))
	return off - asin(clampf(r / flat.length(), 0.0, 1.0)) < deg_to_rad(HALF_FOV)

static func cost(t: RedlineTrack, s: float) -> Vector2i:
	var i := t.path.index_at(s)
	var eye := t.path.positions[i] + Vector3.UP * 2.2 - t.path.dirs[i] * 6.0
	var out := Vector2i.ZERO
	for n in t.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not RenderBudget.drawn_from(g, eye) or not in_view(g, eye, t.path.dirs[i]):
			continue
		if g is MeshInstance3D:
			out += Vector2i((g as MeshInstance3D).mesh.get_surface_count(), RenderBudget.mesh_tris((g as MeshInstance3D).mesh))
		elif g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			var c := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			out += Vector2i(mm.mesh.get_surface_count(), RenderBudget.mesh_tris(mm.mesh) * c)
	return out

func test_budget_all_the_way_round() -> void:
	_measure(RedlineTime.OWN, ["LOW", "MEDIUM"])

func test_budget_with_the_lamps_on() -> void:
	_measure("night", ["MEDIUM"])

func _measure(time: String, presets: Array) -> void:
	for d in _circuits():
		var t := _make(d, true, time)
		for preset: String in presets:
			GraphicsSettings.preset_name = preset
			GraphicsSettings.apply()
			var worst := Vector2i.ZERO
			var s := 0.0
			while s < t.path.length:
				var c := cost(t, s)
				worst = Vector2i(maxi(worst.x, c.x), maxi(worst.y, c.y))
				s += EVERY
			print("BUDGET %s %s %s: %d draws, %d triangles at worst" % [d.id, time, preset, worst.x, worst.y])
			assert_lt(worst.x, MAX_DRAWS + 1, "%s %s: draws" % [d.id, preset])
			assert_lt(worst.y, MAX_TRIS + 1, "%s %s: triangles" % [d.id, preset])
		t.queue_free()

func test_builds_fast_dressed_and_bare() -> void:
	for d in _circuits():
		var t := _make(d, true)
		var ms := t.build_ms
		for _again in 2:  # wall clock: a busy machine gets another go, the build itself must be quick once
			if ms < BUILD_MS:
				break
			t.free()
			t = _make(d, true)
			ms = minf(ms, t.build_ms)
		print("BUILD %s dressed %.0f ms %s" % [d.id, ms, t.world.timings])
		assert_lt(ms, BUILD_MS, "%s: loading with everything" % d.id)
		t.free()
		var bare := _make(d, false)
		print("BUILD %s bare %.0f ms" % [d.id, bare.build_ms])
		assert_true(bare.world == null, "%s: a server builds no scenery" % d.id)
		assert_lt(bare.build_ms, BARE_MS, "%s: a server loads fast" % d.id)
		bare.free()

func test_cars_mirror_the_world_they_race_in_and_nothing_afterwards() -> void:
	for d in _circuits():
		var t := _make(d, true)
		assert_gt((RedlineMaterials.mirrored[&"mirror_side"] as Vector4).w, 3.0, "%s: what stands by the road shows in the paint" % d.id)
		assert_eq((RedlineMaterials.mirrored[&"mirror_over"] as Vector4).w > 0.0, d.id == "neon_bay", "%s: street lamps pass over the car at night only" % d.id)
		t.free()
		assert_eq(RedlineMaterials.mirrored[&"mirror_side"], Vector4.ZERO, "the showroom has no street")

func test_weather_and_start_lights() -> void:
	for d in _circuits():
		var t := _make(d, true)
		var dry := float(t.world.road_mat.get_shader_parameter("wetness"))
		t.set_rain(true, 1.0)
		assert_gt(float(t.world.road_mat.get_shader_parameter("wetness")), dry, "%s: storm wets the road" % d.id)
		assert_true(t.is_raining(), "it rains")
		t.set_rain(false, 0.0)
		assert_near(float(t.world.road_mat.get_shader_parameter("wetness")), dry, 0.001, "and dries")
		t.set_start_lights(3, false)
		assert_eq(t._light_mats.size(), RaceTrack.START_LIGHTS, "five lamps")
		assert_true(t._light_mats[2].albedo_color == RaceTrack.LIGHT_RED and t._light_mats[3].albedo_color == RaceTrack.LIGHT_OFF, "three red")
		t.set_start_lights(0, true)
		assert_true(t._light_mats[4].albedo_color == RaceTrack.LIGHT_GREEN, "go")
		t.queue_free()
