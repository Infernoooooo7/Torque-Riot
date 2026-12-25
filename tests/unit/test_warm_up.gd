extends TestCase
## 2.2.3: effects kept for later are drawn once, unseen, so the first nitro doesn't make the race jerk.

func _mesh(parent: Node, shown: bool, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	mi.material_override = m
	mi.visible = shown
	parent.add_child(mi)
	return mi

func test_hidden_looks_are_drawn_once_and_left_alone() -> void:
	var root := Node3D.new()
	add_child(root)
	var cam := Camera3D.new()
	add_child(cam)
	_mesh(root, true, Color.RED)
	var flame := _mesh(root, false, Color.BLUE)
	var twin := MeshInstance3D.new()
	twin.mesh = flame.mesh
	twin.material_override = flame.material_override
	twin.visible = false
	root.add_child(twin)
	flame.visibility_parent = flame.get_path_to(twin)  # a car's near model names its far one
	var w := WarmUp.run(root, cam)
	assert_true(w != null)
	assert_eq(w.get_child_count(), 1, "one look, shown once; what is visible anyway isn't needed")
	var copy := w.get_child(0) as MeshInstance3D
	assert_true(copy.is_visible_in_tree() and copy.material_override == flame.material_override)
	assert_true((copy.global_transform.basis * copy.get_aabb().size).length() < 0.01, "too small to see")
	assert_true(copy.visibility_parent.is_empty(), "a copy has no partner to look for")
	assert_false(flame.visible, "the effect itself stays off")
	for i in WarmUp.FRAMES + 3:
		await get_tree().process_frame
	assert_false(is_instance_valid(w), "and gone after a few frames")
	root.free()
	cam.free()

func test_nothing_hidden_needs_nothing() -> void:
	var root := Node3D.new()
	add_child(root)
	var cam := Camera3D.new()
	add_child(cam)
	assert_true(WarmUp.run(root, cam) == null)
	root.free()
	cam.free()

func test_effects_share_their_materials() -> void:
	var a := FxLooks.material("tracer", Color.RED)
	assert_true(a == FxLooks.material("tracer", Color.RED), "the same one every shot")
	assert_true(a != FxLooks.material("tracer", Color.BLUE), "each gun its colour")
	assert_true(FxLooks.own("ring") != FxLooks.material("ring"), "a fading ring fades alone")
	var all := FxLooks.samples()
	assert_eq(all.size(), FxLooks.KINDS.size() + 3, "every kind, the shield bubble, a pickup and the fireball")
	for g in all:
		g.free()

## 2.15: the "How to play" card holds the very first match while its effects are being drawn once.
func test_a_held_match_does_not_keep_them_on_screen() -> void:
	for g in FxLooks.samples():
		if (g as MeshInstance3D).mesh == Fireball.mesh():
			var reach: Variant = g.get_instance_shader_parameter(&"reach")
			assert_true(reach != null and float(reach) < 0.01, "a blast has its size from its reach, not from its scale")
		g.free()
	var cam := Camera3D.new()
	add_child(cam)
	var w := WarmUp.run(self, cam, FxLooks.samples())
	get_tree().paused = true
	for i in WarmUp.FRAMES + 3:
		await get_tree().process_frame
	get_tree().paused = false
	assert_false(is_instance_valid(w), "gone although the match stands still")
	cam.free()
