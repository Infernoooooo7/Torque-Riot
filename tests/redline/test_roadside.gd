extends TestCase
## Graphics brief 2, effect 1: plants, stones, cones, barriers and rubble beside REDLINE's roads (Roadside). The same
## on every phone, never where a car can get to, in chunks that go with distance, fewer and nearer on lower levels.

const WORLDS := {"costa_alta": 500, "glacier_pass": 300, "red_mesa": 350, "sakura_heights": 500, "neon_bay": 120, "crown_city": 120}  ## id -> at least so many things
const AIR := 0.45  ## m a thing's foot may be off the ground that is drawn (a triangle cuts a corner)

func _init() -> void:
	timeout_s = 600.0

func before_each() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.preset_name = "HIGH"
	GraphicsSettings.apply()

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func _track(id: String) -> RedlineTrack:
	var t := RedlineTrack.new()
	t.track_def = load("res://data/redline/tracks/%s.tres" % id)
	add_child(t)
	return t

static func _layout(r: Roadside) -> Dictionary:  ## node name -> [transforms, tints]
	var out := {}
	for n in r.nodes:
		out[String(n.name)] = [n.get_meta(&"xforms"), n.get_meta(&"tints")]
	return out

func test_nothing_stands_where_cars_go() -> void:
	for id: String in WORLDS:
		var t := _track(id)
		await physics_frames(1)
		var w := t.world
		var r := w.roadside
		assert_true(r != null, "%s has a roadside" % id)
		if r == null:
			t.queue_free()
			continue
		var count := 0
		var close := 0
		var covered := 0
		var floating := 0
		var kinds := {}
		for n in r.nodes:
			var far := maxf(n.multimesh.mesh.get_aabb().size.x, n.multimesh.mesh.get_aabb().size.z) * 0.5
			for xf: Transform3D in n.get_meta(&"xforms"):
				count += 1
				kinds[n.get_meta(&"what")] = true
				var solid := String(n.get_meta(&"what")) != "plants"
				# a plant may lean over the wall by a leaf, a solid thing stays a hand's breadth off it
				close += 1 if w.gap(xf.origin, 30.0) < (far * xf.basis.get_scale().x * 0.72 if solid else 0.25) else 0
				var i := t.path.closest(xf.origin)
				covered += 1 if t.covered_at(i) and w.gap(xf.origin, 30.0) < 3.0 else 0
				if w is RedlineOpenWorld:
					var ground := (w as RedlineOpenWorld).ground.at(xf.origin.x, xf.origin.z)
					floating += 1 if xf.origin.y < ground - 1.6 else 0
		print("  %s: %d things of %d kinds in %d chunks (%.0f ms), %d too close, %d under a roof, %d under the ground" % [id, count, kinds.size(), r.nodes.size(), float(w.timings.get("roadside", 0.0)), close, covered, floating])
		assert_gt(count, WORLDS[id], "%s: things beside the road" % id)
		assert_gt(kinds.size(), 2, "%s: of several kinds" % id)
		assert_eq(close, 0, "%s: none in a car's way" % id)
		assert_eq(covered, 0, "%s: none in a tunnel or gallery" % id)
		assert_eq(floating, 0, "%s: none under the ground" % id)
		assert_lt(float(w.timings.get("roadside", 0.0)), 700.0, "%s: quick to lay out" % id)
		t.queue_free()
		await physics_frames(1)

func test_the_same_on_every_phone() -> void:
	var t := _track("costa_alta")
	await physics_frames(1)
	var first := _layout(t.world.roadside)
	assert_gt(first.size(), 5)
	GraphicsSettings.preset_name = "LOW"  # another phone, another quality
	GraphicsSettings.apply()
	var u := _track("costa_alta")
	await physics_frames(1)
	var again := _layout(u.world.roadside)
	assert_eq(again.hash(), first.hash(), "the same things in the same places")
	var place := RedlineRoadside.new(u.world)
	var set_b: RoadsideSet = place.look().duplicate()
	set_b.layout_seed += 1
	var other := Roadside.new(place, set_b, u.world.root)
	assert_ne(_layout(other).hash(), first.hash(), "another seed, another roadside")
	for x in [t, u]:
		(x as Node).queue_free()
	await physics_frames(1)

func test_they_differ_from_each_other() -> void:
	var t := _track("costa_alta")
	await physics_frames(1)
	var sizes := {}
	var turns := PackedFloat32Array()
	var tints := PackedFloat32Array()
	var along := {}
	for n in t.world.roadside.nodes:
		if String(n.get_meta(&"what")) != "plants":
			continue
		var tint: PackedColorArray = n.get_meta(&"tints")
		var k := 0
		for xf: Transform3D in n.get_meta(&"xforms"):
			turns.append(xf.basis.get_euler().y)
			tints.append(tint[k].g)
			sizes[snappedf(xf.basis.get_scale().y, 0.01)] = true
			var at := int(t.path.dists[t.path.closest(xf.origin)] / 20.0)
			along[at] = int(along.get(at, 0)) + 1
			k += 1
	assert_gt(sizes.size(), 25, "many sizes")
	var a := Array(turns)
	assert_lt(float(a.min()), -2.5, "turned every way")
	assert_gt(float(a.max()), 2.5, "turned every way")
	var b := Array(tints)
	assert_gt(float(b.max()) - float(b.min()), 0.15, "no two quite the same colour")
	# in patches, not sown evenly: some stretches have none, some more than twice the usual
	var bins := int(t.path.length / 20.0)
	var mean := float(turns.size()) / bins
	var most := 0
	for k: int in along:
		most = maxi(most, int(along[k]))
	assert_gt(float(most), mean * 1.9, "thick in places")
	assert_lt(along.size(), bins, "and bare in others")
	t.queue_free()

func test_chunks_end_with_distance() -> void:
	var t := _track("sakura_heights")
	await physics_frames(1)
	var r := t.world.roadside
	for n in r.nodes:
		var box := AABB(n.position, Vector3.ZERO)
		for xf: Transform3D in n.get_meta(&"xforms"):
			box = box.expand(xf.origin)
		assert_true(n.custom_aabb.has_volume(), "%s says how big it is" % n.name)
		assert_true((n.transform * n.custom_aabb).grow(0.01).encloses(box), "%s: all of it inside its box" % n.name)
		assert_lt(maxf(box.size.x, box.size.z), Roadside.CHUNK * 1.7, "%s is one stretch of road" % n.name)
		assert_gt(n.visibility_range_end, 20.0, "%s ends somewhere" % n.name)
		assert_lt(n.visibility_range_end, 330.0, "%s ends somewhere" % n.name)
		assert_eq(n.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadow pass for clutter")
	t.queue_free()

func test_lower_levels_draw_less() -> void:
	var t := _track("costa_alta")
	await physics_frames(1)
	var r := t.world.roadside
	var seen := {}
	for level: String in ["LOW", "MEDIUM", "HIGH"]:
		GraphicsSettings.preset_name = level
		GraphicsSettings.apply()
		var count := 0
		var far := 0.0
		for n in r.nodes:
			var mm := n.multimesh
			count += mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			far += n.visibility_range_end / r.nodes.size()
		seen[level] = [count, far]
		print("  %s: %d drawn at most, chunks end %.0f m away" % [level, count, far])
	assert_lt(int(seen["LOW"][0]), int(int(seen["HIGH"][0]) * 0.5), "LOW draws under half of them")
	assert_lt(int(seen["MEDIUM"][0]), int(seen["HIGH"][0]))
	assert_lt(float(seen["LOW"][1]), float(seen["MEDIUM"][1]), "and stops nearer")
	assert_lt(float(seen["MEDIUM"][1]), float(seen["HIGH"][1]))
	t.queue_free()

## The kit's meshes carry simpler copies of themselves for the distance (the engine picks one per chunk).
func test_the_kit_is_light() -> void:
	for what: StringName in Roadside.SOLID:
		var m := Roadside.mesh_of(what)
		assert_true(m != null, "%s is there" % what)
		if m == null:
			continue
		var tris := RenderBudget.mesh_tris(m)
		assert_eq(m.get_surface_count(), 1, "%s: one draw" % what)
		assert_lt(tris, 341, "%s: %d triangles" % [what, tris])
		if tris > 100:
			var lods: Variant = RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", [])
			assert_gt((lods as Array).size(), 0, "%s has a simpler copy" % what)

## Steep ground keeps no loose things: every kind says how steep is too steep.
func test_slopes_stay_clear() -> void:
	var t := _track("glacier_pass")
	await physics_frames(1)
	var place := RedlineRoadside.new(t.world)
	var limit := {}
	for k in place.look().kinds:
		var what := &"plants" if Roadside.CARDS.has(k.what) else k.what
		limit[what] = maxf(float(limit.get(what, 0.0)), k.max_slope)
	var steep := 0
	var count := 0
	for n in t.world.roadside.nodes:
		for xf: Transform3D in n.get_meta(&"xforms"):
			count += 1
			var up := (t.world as RedlineOpenWorld).ground.normal(xf.origin.x, xf.origin.z)
			var i := t.path.closest(xf.origin)
			if t.world.gap(xf.origin, 40.0) > 13.5:  # beyond the verge the terrain is what you see
				steep += 1 if rad_to_deg(acos(clampf(up.y, -1.0, 1.0))) > float(limit[n.get_meta(&"what")]) + 9.0 else 0
			assert_true(i >= 0)
	assert_gt(count, 100)
	assert_eq(steep, 0, "none on a cliff")
	t.queue_free()
