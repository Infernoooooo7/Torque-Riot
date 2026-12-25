extends TestCase
## Graphics brief, effect 6: one baked, tileable noise picture, Perlin noise in three sizes and Voronoi cracks. Read in
## world space at two scales it breaks up colour and roughness and says where dirt, cracks and puddles are.

const GROUND := ["redline/road", "redline/yard", "redline/strip", "race_road", "surface"]
const N := 512
const CRACK := 0.25  ## the Voronoi channel is lower than this on a border between two cells

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func test_one_picture_that_repeats_without_a_seam() -> void:
	var img := SurfaceValues.NOISE.get_image()
	assert_eq(img.get_size(), Vector2i(N, N))
	assert_true(img.has_mipmaps(), "so that nothing flickers far away")
	assert_eq(img.get_format(), Image.FORMAT_RGBA8, "not squeezed: its channels have nothing to do with each other")
	var b := img.get_data()
	for c in 4:
		var name_ := "rgba"[c]
		var sum := 0.0
		var sq := 0.0
		var inside := 0.0
		var seam := 0.0
		for i in N * N:
			var v := b[i * 4 + c] / 255.0
			sum += v
			sq += v * v
		for y in N:
			seam += absi(b[(y * N + N - 1) * 4 + c] - b[y * N * 4 + c]) + absi(b[((N - 1) * N + y) * 4 + c] - b[y * 4 + c])
			inside += absi(b[(y * N + 200) * 4 + c] - b[(y * N + 201) * 4 + c]) + absi(b[(200 * N + y) * 4 + c] - b[(201 * N + y) * 4 + c])
		var mean := sum / (N * N)
		assert_near(mean, 0.5, 0.01, name_ + ": neither lightens nor darkens on the whole")
		assert_near(sqrt(sq / (N * N) - mean * mean), 0.17, 0.01, name_ + ": the same spread as the others")
		assert_lt(seam, inside * 1.6, name_ + ": its edges fit together")

func test_the_voronoi_channel_draws_thin_cracks() -> void:
	var b := SurfaceValues.NOISE.get_image().get_data()
	var on := 0
	var thick := 0
	for y in range(0, N, 2):
		for x in range(0, N, 2):
			if b[(y * N + x) * 4 + 3] >= CRACK * 255.0:
				continue
			on += 1
			var all_round := true
			for d: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
				all_round = all_round and b[(posmod(y + d.y, N) * N + posmod(x + d.x, N)) * 4 + 3] < CRACK * 255.0
			thick += int(all_round)
	var share := on / (N * N / 4.0)
	assert_true(share > 0.03 and share < 0.12, "cracks cover %.1f %%" % (share * 100.0))
	assert_lt(thick / float(on), 0.05, "lines, not blots")

func _materials(root: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var all: Array = [g.material_override]
		var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else ((g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null else null)
		for s in mesh.get_surface_count() if mesh != null else 0:
			all.append(mesh.surface_get_material(s))
			if g is MeshInstance3D:
				all.append((g as MeshInstance3D).get_surface_override_material(s))
		for m: Variant in all:
			if m is ShaderMaterial and not out.has(m):
				out.append(m)
	return out

func test_everything_in_both_games_reads_that_one_picture() -> void:
	GreyboxArena.force_dressing = true
	var seen := {}
	for at: Array in [["yard", "harbor"], ["yard", "crown_city"], ["circuit", "riot_ring"], ["redline", "costa_alta"], ["redline", "neon_bay"]]:
		var a: GreyboxArena
		if at[0] == "yard":
			a = load("res://src/arena/greybox_arena.tscn").instantiate()
			a.theme_id = at[1]
		elif at[0] == "circuit":
			var r := RaceTrack.new()
			r.track_def = load("res://data/tracks/%s.tres" % at[1])
			r.theme_id = "winter"
			a = r
		else:
			a = Redline.make_arena({"track": at[1]})
		add_child(a)
		await physics_frames(1)
		for m in _materials(a):
			for u: Dictionary in m.shader.get_shader_uniform_list():
				if u["name"] == "noise_tex":
					assert_eq(m.get_shader_parameter(&"noise_tex"), SurfaceValues.NOISE, "%s: %s" % [at[1], m.shader.resource_path.get_file()])
					seen[m.shader.resource_path.trim_prefix("res://src/shaders/").trim_suffix(".gdshader")] = true
		a.queue_free()
		await get_tree().process_frame
	for path: String in GROUND:
		assert_true(seen.has(path), "%s is broken up by noise (found %s)" % [path, seen.keys()])

## It used to be worked out on the phone at every start, in two sizes for the two games.
func test_nothing_makes_noise_pictures_while_playing() -> void:
	var dirs: Array[String] = ["res://src"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(d):
			dirs.append(d.path_join(sub))
		for f in DirAccess.get_files_at(d):
			if f.get_extension() == "gd":
				var code := FileAccess.get_file_as_string(d.path_join(f))
				assert_false(code.contains("get_seamless_image") or code.contains("NoiseTexture2D"), f)

func test_swings_are_the_briefs() -> void:
	var v := SurfaceValues.shared()
	assert_true(v.color_swing >= 0.1 and v.color_swing <= 0.15, "colour varies by 10 to 15 %")
	assert_true(v.rough_swing >= 0.1 and v.rough_swing <= 0.2, "roughness by 0.1 to 0.2")
	for path: String in GROUND:
		var code := FileAccess.get_file_as_string("res://src/shaders/%s.gdshader" % path)
		assert_true(code.contains("noise.gdshaderinc"), path + ": the same two scales")

## Desert and lava ground lay there like tiles, one picture every 4.5 m. Now noise shifts it from patch to patch, and
## its relief and roughness go along.
func test_ground_pictures_are_shifted_from_patch_to_patch() -> void:
	for path: String in ["redline/road", "redline/yard", "race_road"]:
		var code := FileAccess.get_file_as_string("res://src/shaders/%s.gdshader" % path)
		assert_true(code.contains("noise_shift("), path)
		assert_true(code.contains("texture(orm_tex, uv + here)"), path + ": roughness of the same patch")
		assert_true(code.contains("ground_lean(normal_tex, uv, here, VERTEX)"), path + ": relief of the same patch")

func test_weathering_is_a_setting() -> void:
	assert_false(GraphicsSettings.PRESETS.find("LOW").weathering)
	for p: String in ["MEDIUM", "HIGH", "ULTRA", "RTX UNLOCKED"]:
		assert_true(GraphicsSettings.PRESETS.find(p).weathering, p)
	GraphicsSettings.set_override("weathering", false)
	assert_near(SurfaceValues.sent_noise.x, SurfaceValues.shared().color_swing, 0.001, "the colour is never flat: it costs nothing")
	assert_eq(Vector3(SurfaceValues.sent_noise.y, SurfaceValues.sent_noise.z, SurfaceValues.sent_noise.w), Vector3.ZERO)
	GraphicsSettings.set_override("weathering", true)
	assert_true(SurfaceValues.sent_noise.y > 0.0 and SurfaceValues.sent_noise.z > 0.0 and SurfaceValues.sent_noise.w > 0.0)
	assert_true(EffectCost.EFFECTS.values().any(func(e: Array) -> bool: return e[0] == "weathering"), "the speed test measures it")
