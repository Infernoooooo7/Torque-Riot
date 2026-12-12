class_name LicenseCheck
extends RefCounted
## License ledger validation and CREDITS.md generation (SPEC §11).
## Ledger: {"entries": [{path, name?, source, url, author, license, date_fetched, modifications, terms?}]}
## `path` is relative to the parent of the assets dir ("assets/hdri/x.hdr"); a path ending in "/"
## covers every file below it (one entry per multi-file asset).

const REQUIRED_KEYS: PackedStringArray = ["path", "source", "url", "author", "license", "date_fetched", "modifications"]
const ALLOWED_LICENSES: PackedStringArray = ["CC0-1.0", "CC0", "MIT", "OFL-1.1", "original", "royalty-free"]
const TOP_LEVEL_IGNORED: PackedStringArray = ["licenses.json", "manifest.json"]
const SIDECAR_SUFFIXES: PackedStringArray = [".import", ".uid"]
const IGNORED_DIRS: PackedStringArray = ["raw"]

static func find_problems(assets_dir: String, ledger_path: String) -> PackedStringArray:
	var problems: PackedStringArray = []
	var base := assets_dir.get_base_dir()
	var entries := _load_entries(ledger_path, problems)
	var files := _list_files(assets_dir, base)
	var covered: Dictionary = {}
	var seen_paths: Dictionary = {}
	for raw: Variant in entries:
		if not raw is Dictionary:
			problems.append("ledger entry is not an object: %s" % str(raw))
			continue
		var e: Dictionary = raw
		if seen_paths.has(str(e.get("path", ""))):
			problems.append("%s: duplicate ledger entry" % str(e.get("path")))
			continue
		seen_paths[str(e.get("path", ""))] = true
		var missing: PackedStringArray = []
		for k in REQUIRED_KEYS:
			if not e.has(k) or str(e[k]).strip_edges().is_empty():
				missing.append(k)
		var path := str(e.get("path", "?"))
		var matched := false
		for f in files:
			if f == path or (path.ends_with("/") and f.begins_with(path)):
				covered[f] = true
				matched = true
		if not matched:
			problems.append("%s: stale ledger entry (no such file)" % path)
		if not missing.is_empty():
			problems.append("%s: missing keys %s" % [path, ", ".join(missing)])
			continue
		var lic := str(e["license"])
		if not ALLOWED_LICENSES.has(lic):
			problems.append("%s: license '%s' not allowed" % [path, lic])
		elif lic == "royalty-free" and str(e.get("terms", "")).strip_edges().is_empty():
			problems.append("%s: royalty-free needs 'terms'" % path)
	for f in files:
		if not covered.has(f):
			problems.append("%s: no ledger entry" % f)
	return problems

static func credits_markdown(ledger_path: String) -> String:
	var ignored: PackedStringArray = []
	var entries := _load_entries(ledger_path, ignored)
	var lines: PackedStringArray = ["# Credits", "",
		"Torque Riot uses the following assets. Generated from assets/licenses.json — do not edit by hand.", ""]
	if entries.is_empty():
		lines.append("_No third-party assets yet._")
	for raw: Variant in entries:
		if not raw is Dictionary:
			continue
		var e: Dictionary = raw
		lines.append("- **%s** by %s — %s — %s (%s)" % [str(e.get("name", e.get("path", "?"))),
			str(e.get("author", "?")), str(e.get("license", "?")), str(e.get("source", "?")), str(e.get("url", "?"))])
	return "\n".join(lines) + "\n"

static func _load_entries(ledger_path: String, problems: PackedStringArray) -> Array:
	if not FileAccess.file_exists(ledger_path):
		problems.append("ledger missing: " + ledger_path)
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ledger_path))
	if not data is Dictionary or not (data as Dictionary).get("entries") is Array:
		problems.append("ledger is not {\"entries\": [...]}: " + ledger_path)
		return []
	return (data as Dictionary)["entries"]

static func _list_files(dir_path: String, base: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.include_hidden = true
	for sub in dir.get_directories():
		if dir_path.get_base_dir() == base and IGNORED_DIRS.has(sub):
			continue
		out.append_array(_list_files(dir_path.path_join(sub), base))
	var at_top := dir_path.get_base_dir() == base
	var names := dir.get_files()
	for f in names:
		if f == ".gdignore" or (at_top and TOP_LEVEL_IGNORED.has(f)) or _is_sidecar(f, names):
			continue
		out.append(dir_path.path_join(f).trim_prefix(base).trim_prefix("/"))
	return out

## Godot sidecars ("x.png.import", "x.gd.uid") are ignored only when the file they describe exists.
static func _is_sidecar(file_name: String, siblings: PackedStringArray) -> bool:
	for suffix in SIDECAR_SUFFIXES:
		if file_name.ends_with(suffix) and siblings.has(file_name.trim_suffix(suffix)):
			return true
	return false
