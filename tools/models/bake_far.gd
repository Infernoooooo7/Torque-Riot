extends Node
## Bakes what the games used to read back from the renderer while playing (2.13.1): each RIOT car's and gun's
## far-away mesh, where the gun stands on each roof, and the traffic cars the scrapyard presses.
## Run after a car or gun model changes:
## $GODOT --headless --path . res://tools/models/bake_far.tscn

func _ready() -> void:
	var cars := Prefs.GARAGE.CARS
	for path: String in [CarLod.BAKED, Turret.BAKED, CoverKit.TO_PRESS]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	for car in cars.built_for_riot():
		_save(CarLod.build_body(car), CarLod.baked_path(car))
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": car}, 1)
		cars.turrets[car] = v.measure_turret()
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
