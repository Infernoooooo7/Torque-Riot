extends SceneTree
## Prints every array and dictionary in data/**/*.tres (path, property, hash of the value), so an
## exported pack can be compared with the source: scripts/check_export_data.sh.

func _init() -> void:
	_walk("res://data")
	quit()

func _walk(dir: String) -> void:
	for f: String in ResourceLoader.list_directory(dir):
		var p := dir.path_join(f)
		if f.ends_with("/"):
			_walk(p.trim_suffix("/"))
		elif f.ends_with(".tres"):
			var r := load(p) as Resource
			if r == null:
				print("PROBE %s MISSING" % p)
				continue
			for pr: Dictionary in r.get_property_list():
				if int(pr["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and int(pr["type"]) >= TYPE_DICTIONARY:
					var v: Variant = r.get(pr["name"])
					print("PROBE %s %s %d %d" % [p, pr["name"], v.size(), hash(var_to_str(v)) if not (v is Array and (v as Array).get_typed_class_name() != &"") else 0])
