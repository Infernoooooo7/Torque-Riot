class_name RedlineSave
extends RefCounted
## One REDLINE progress file: credits, cars, upgrades, paint, stars. JSON (never builds objects from
## a file), versioned; anything unreadable or out of range is dropped, never trusted. Written to a
## temporary file and renamed, so a crash leaves the old or the new save, not half of one.

const VERSION := 1
const TMP := ".tmp"
const BAD := ".bad"  ## an unreadable save is kept here instead of being overwritten
const CREDITS_MAX := 99_999_999

var path: String
var data: Dictionary = {}

func _init(p_path: String) -> void:
	path = p_path
	data = clean({})

func exists() -> bool:
	return FileAccess.file_exists(path)

func load_file() -> void:
	var raw: Variant = read_json(path)
	if raw == null:
		if FileAccess.file_exists(path):
			DirAccess.rename_absolute(path, path + BAD)
		raw = read_json(path + TMP)  # a crash between removing the old file and the rename (Windows)
	data = clean(raw)

func save_file() -> bool:
	return write_json(path, data)

func reset() -> void:
	data = clean({})
	save_file()

static func write_json(p: String, d: Dictionary) -> bool:
	var f := FileAccess.open(p + TMP, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	return DirAccess.rename_absolute(p + TMP, p) == OK

## The dictionary in a file, or null when it is missing or damaged (no engine errors either way).
static func read_json(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		return null
	var bytes := FileAccess.get_file_as_bytes(p)
	for b in bytes:
		if b == 0 or b > 127:  # the game writes plain ASCII
			return null
	var j := JSON.new()
	return j.data if j.parse(bytes.get_string_from_ascii()) == OK and j.data is Dictionary else null

static func _num(v: Variant, lo: int, hi: int, fallback: int) -> int:
	return clampi(int(v), lo, hi) if (v is int or (v is float and is_finite(v))) else fallback

## A safe save from anything: known cars and events only, everything in range.
static func clean(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	var cars := {}
	for c in RedlineCars.cars():
		cars[str(c.id)] = c
	var owned: Array[String] = []
	var had: Array = d["owned"] if d.get("owned") is Array else []
	for c in RedlineCars.cars():
		if c.price == 0 or had.has(str(c.id)):
			owned.append(str(c.id))
	var levels := {}
	var paint := {}
	var styles := {}
	var raw_levels: Dictionary = d["levels"] if d.get("levels") is Dictionary else {}
	var raw_paint: Dictionary = d["paint"] if d.get("paint") is Dictionary else {}
	var raw_styles: Dictionary = d["styles"] if d.get("styles") is Dictionary else {}
	for id: String in cars:
		if raw_styles.get(id) is Dictionary:
			styles[id] = RedlineLivery.clean(raw_styles[id])
		if raw_levels.has(id):
			levels[id] = RedlineUpgrades.sanitize(raw_levels[id])
		if raw_paint.get(id) is String and Color.html_is_valid(raw_paint[id]):
			paint[id] = Color.html(raw_paint[id]).to_html(false)
	var events := {}
	var raw_events: Dictionary = d["events"] if d.get("events") is Dictionary else {}
	for e in RedlineCareer.DEF.events:
		if raw_events.get(e.id) is Dictionary:
			var r: Dictionary = raw_events[e.id]
			events[e.id] = {"stars": _num(r.get("stars"), 0, (1 << RedlineCareer.STARS) - 1, 0), "best": _num(r.get("best"), 0, NetConstants.MAX_KARTS, 0)}
	var arcade := {}
	var raw_arcade: Dictionary = d["arcade"] if d.get("arcade") is Dictionary else {}
	for key: Variant in raw_arcade:
		var best := _num(raw_arcade[key], 0, CREDITS_MAX, 0)
		if key is String and best > 0 and RedlineArcade.is_key(key):
			arcade[key] = best
	var selected := str(d.get("selected", ""))
	return {"version": VERSION, "credits": _num(d.get("credits"), 0, CREDITS_MAX, RedlineRewards.ECONOMY.start_credits),
		"owned": owned, "levels": levels, "paint": paint, "styles": styles, "selected": selected if owned.has(selected) else owned[0],
		"events": events, "arcade": arcade, "daily": RedlineDaily.clean(d.get("daily")), "races": _num(d.get("races"), 0, CREDITS_MAX, 0), "unlocked": bool(d.get("unlocked") == true)}
