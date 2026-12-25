extends Node
## Bakes what the games used to read back from the renderer while playing (2.13.1): each RIOT car's and gun's
## far-away mesh, where the gun stands on each roof and the lamps shine from, and the traffic cars the scrapyard presses.
## Run after a car or gun model changes:
## $GODOT --headless --path . res://tools/models/bake_far.tscn

const BAR_END := 0.12  ## m from the outer end of a light bar to where it shines from
const MIDDLE := 0.1  ## m: a lamp no wider than this is one in the middle of the car

func _ready() -> void:
	var cars := Prefs.GARAGE.CARS
	for path: String in [CarLod.BAKED, Turret.BAKED, CoverKit.TO_PRESS]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	cars.lamps_head.resize(cars.count())
	cars.lamps_tail.resize(cars.count())
	for car in cars.built_for_riot():
		_save(CarLod.build_body(car), CarLod.baked_path(car))
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": car}, 1)
		cars.turrets[car] = v.measure_turret()
		cars.lamps_head[car] = _lamp(v, "headlight")
		cars.lamps_tail[car] = _lamp(v, "taillight")
		v.free()
	ResourceSaver.save(cars, cars.resource_path)
	var t := Turret.new()
	add_child(t)
	for f in DirAccess.get_files_at(GunLook.DIR):
		if f.ends_with(".tres"):
			t.set_gun(StringName(f.get_basename()))
			_save(t.build_far(), Turret.baked_path(t.look.id))
	for kind in CoverKit.CARS:
		ResourceSaver.save(CoverKit.arrays_to_press(kind), CoverKit.TO_PRESS % kind, ResourceSaver.FLAG_COMPRESS)
	for s in RedlineCars.cars():
		var v := RedlineCarVisual.new()
		add_child(v)
		v.setup_preview()
		v.show_car(s)
		_write_roof(s.resource_path, v.measure_roof())
		v.free()
	print("BAKED")
	get_tree().quit()

## Where the right-hand lamp of a kind shines from: the middle of its face; near the outer end of a bar across the car.
func _lamp(v: KartVisual, kind: String) -> Vector3:
	var box := AABB(Vector3.INF, Vector3.ZERO)
	for n in v.get_node(^"Body").find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if v.far_body() == mi or not mi.mesh is ArrayMesh:
			continue
		var xf := v.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			if KartVisual.surface_kind((mi.mesh as ArrayMesh).surface_get_name(s)) != kind:
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for t in range(0, idx.size(), 3):
				var tri: Array[Vector3] = [xf * at[idx[t]], xf * at[idx[t + 1]], xf * at[idx[t + 2]]]
				if tri.all(func(p: Vector3) -> bool: return p.x <= 0.0):
					continue  # the left-hand one
				for p in tri:
					p.x = maxf(p.x, 0.0)
					box = AABB(p, Vector3.ZERO) if box.position == Vector3.INF else box.expand(p)
	assert(box.position != Vector3.INF, "no %s" % kind)
	var mid := box.get_center()
	return Vector3(0.0 if box.end.x < MIDDLE else maxf(mid.x, box.end.x - BAR_END), mid.y, box.position.z if kind == "headlight" else box.end.z).snappedf(0.001)

## The specs are written by hand: only this line is ours.
func _write_roof(path: String, at: Vector3) -> void:
	var lines := FileAccess.get_file_as_string(path).split("\n")
	var line := "roof = Vector3(%s, %s, %s)" % [String.num(at.x, 4), String.num(at.y, 4), String.num(at.z, 4)]
	var out := PackedStringArray()
	for l in lines:
		if l.begins_with("roof = "):
			continue
		out.append(l)
		if l.begins_with("model = "):
			out.append(line)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(out))

func _save(m: ArrayMesh, path: String) -> void:
	for s in m.get_surface_count():
		m.surface_set_material(s, null)
	ResourceSaver.save(m, path, ResourceSaver.FLAG_COMPRESS)
