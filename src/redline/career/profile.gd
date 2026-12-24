class_name RedlineProfile
## The player's REDLINE progress (docs/redline/CONTRACT.md). Everything goes through save(): the
## earned career, or - while the owner is signed in - a separate owner save, so owner tests never
## touch what was earned.

const CAREER_PATH := "user://redline.cfg"
const OWNER_PATH := "user://redline_owner_save.cfg"

static var career: RedlineSave
static var sandbox: RedlineSave
static var _career_path: String = CAREER_PATH
static var _owner_path: String = OWNER_PATH

static var credits: int:
	get: return int(save().data["credits"])
static var owned: Array[String]:  ## car ids the player may drive
	get: return _owned()
static var selected: String:
	get: return _selected()

## Tests: other files. Drops what was loaded.
static func use_paths(career_path: String, owner_path: String) -> void:
	_career_path = career_path
	_owner_path = owner_path
	career = null
	sandbox = null

static func earned() -> RedlineSave:
	if career == null:
		career = RedlineSave.new(_career_path)
		career.load_file()
	return career

static func save() -> RedlineSave:
	if not RedlineAdmin.signed_in():
		return earned()
	if sandbox == null:
		sandbox = RedlineSave.new(_owner_path)
		sandbox.load_file()
		if not sandbox.exists():  # the owner's first visit starts from the earned career
			sandbox.data = earned().data.duplicate(true)
			sandbox.data["unlocked"] = true
	return sandbox

# ------------------------------------------------------------------ owner

## Signed in with "Everything unlocked": every car, free upgrades, all events.
static func unlocked() -> bool:
	return RedlineAdmin.signed_in() and bool(save().data["unlocked"])

static func set_unlocked(on: bool) -> void:
	if RedlineAdmin.signed_in():
		save().data["unlocked"] = on
		save().save_file()

static func set_credits(amount: int) -> void:
	if RedlineAdmin.signed_in():
		save().data["credits"] = clampi(amount, 0, RedlineSave.CREDITS_MAX)
		save().save_file()

static func reset_career() -> void:
	if RedlineAdmin.signed_in():
		earned().reset()

## Owner: a level for one path, up or down.
static func set_level(id: String, path: String, level: int) -> void:
	if unlocked():
		var lv := levels(id)
		lv[path] = level
		_store_levels(id, lv)

static func set_all_levels(id: String, level: int) -> void:
	if unlocked():
		var lv := levels(id)
		for p: String in lv:
			lv[p] = level
		_store_levels(id, lv)

# ------------------------------------------------------------------ cars

static func _owned() -> Array[String]:
	var out: Array[String] = []
	var all := unlocked()
	for c in RedlineCars.cars():
		if all or c.price == 0 or (save().data["owned"] as Array).has(str(c.id)):
			out.append(str(c.id))
	return out

static func _selected() -> String:
	var id := str(save().data["selected"])
	return id if owns(id) else str(RedlineCars.cars()[0].id)

static func owns(id: String) -> bool:
	return owned.has(id)

static func buy(id: String) -> bool:
	var spec := RedlineCars.car(id)
	if str(spec.id) != id or owns(id) or credits < spec.price:
		return false
	var s := save()
	s.data["credits"] = credits - spec.price
	(s.data["owned"] as Array).append(id)
	s.data["selected"] = id
	return s.save_file()

static func select(id: String) -> bool:
	if not owns(id):
		return false
	save().data["selected"] = id
	return save().save_file()

static func levels(id: String) -> Dictionary:
	return RedlineUpgrades.sanitize((save().data["levels"] as Dictionary).get(id, {}))

static func _store_levels(id: String, lv: Dictionary) -> void:
	(save().data["levels"] as Dictionary)[id] = RedlineUpgrades.sanitize(lv)
	save().save_file()

static func stats(id: String) -> RedlineStats:
	return RedlineUpgrades.stats(RedlineCars.car(id), levels(id))

## Credits for the next level of `path` (0 = at the top, or free for the owner).
static func upgrade_cost(id: String, path: String) -> int:
	return 0 if unlocked() else RedlineUpgrades.cost(RedlineCars.car(id), path, int(levels(id).get(path, 0)))

static func can_upgrade(id: String, path: String) -> bool:
	return owns(id) and RedlineUpgrades.RULES.ids.has(path) and int(levels(id)[path]) < RedlineUpgrades.RULES.max_level \
		and credits >= upgrade_cost(id, path)

static func upgrade(id: String, path: String) -> bool:
	if not can_upgrade(id, path):
		return false
	save().data["credits"] = credits - upgrade_cost(id, path)
	var lv := levels(id)
	lv[path] = int(lv[path]) + 1
	_store_levels(id, lv)
	return true

static func paint(id: String) -> Color:
	var p := str((save().data["paint"] as Dictionary).get(id, ""))
	return Color.html(p) if Color.html_is_valid(p) else RedlineCars.car(id).default_paint

static func set_paint(id: String, c: Color) -> void:
	(save().data["paint"] as Dictionary)[id] = c.to_html(false)
	save().save_file()

## Pattern, second colour and finish of a car (RedlineLivery).
static func style(id: String) -> Dictionary:
	return RedlineLivery.clean((save().data["styles"] as Dictionary).get(id))

static func set_style(id: String, d: Dictionary) -> void:
	(save().data["styles"] as Dictionary)[id] = RedlineLivery.clean(d)
	save().save_file()

static func look(id: String) -> Dictionary:
	var out := {"car": id, "paint": paint(id).to_html(false), "levels": levels(id)}
	out.merge(style(id))
	return out

## The car sent over LAN and driven in every REDLINE race.
static func player_look() -> Dictionary:
	return look(selected)

# ------------------------------------------------------------------ events and rewards

static func progress() -> Dictionary:
	return save().data["events"]

static func event_open(e: RedlineEvent) -> bool:
	return unlocked() or RedlineCareer.event_open(progress(), e)

static func chapter_open(chapter: int) -> bool:
	return unlocked() or RedlineCareer.chapter_open(progress(), chapter)

## Pays for a finished race and saves. `result`: RedlineMode.result_for() plus "event" (career id or
## ""), "prize", "finished", "clean" and "rating" (the player's car). Returns the receipt the
## rewards screen shows.
static func award(result: Dictionary) -> Dictionary:
	var e := RedlineCareer.event(str(result.get("event", "")))
	var s := save()
	var before := credits
	var next_before := RedlineCareer.next_event(progress())
	var bits_before := 0
	var bits := 0
	var first_win := false
	var prize := int(result.get("prize", 0))
	if e != null:
		var place := int(result.get("place", 0)) if bool(result.get("finished", true)) else 0
		var old: Dictionary = progress().get(e.id, {"stars": 0, "best": 0})
		bits_before = int(old["stars"])
		first_win = place == 1 and int(old["best"]) != 1
		if int(old["best"]) == 1:
			prize = RedlineRewards.round_credits(prize * RedlineRewards.ECONOMY.repeat_share)
		bits = RedlineCareer.stars_for(e, result, int(result.get("rating", 0)))
		var best := int(old["best"])
		if place > 0:
			best = place if best == 0 else mini(best, place)
		progress()[e.id] = {"stars": bits_before | bits, "best": best}
	var new_bits := bits & ~bits_before
	var paid := RedlineRewards.lines(result, prize, RedlineCareer.star_count(new_bits), first_win)
	var daily := str(result.get("daily", ""))
	var extra := RedlineDaily.earned(daily, int(result.get("place", 0)), bool(result.get("finished", true)))
	if extra > 0:
		s.data["daily"] = RedlineDaily.after(daily)
		paid.append(["Daily bonus, day %d" % RedlineDaily.streak(daily), extra])
	var arcade := RedlineArcade.by_id(str(result.get("arcade", "")))
	var points := roundi(float(result.get("points", 0.0)))
	var old_best := 0
	if arcade != null:
		old_best = arcade_best(arcade.id, str(result.get("track", "")))
		if arcade.beats(points, old_best):
			s.data["arcade"][RedlineArcade.best_key(arcade.id, str(result["track"]))] = points
	s.data["credits"] = mini(before + RedlineRewards.total(paid), RedlineSave.CREDITS_MAX)
	s.data["races"] = int(s.data["races"]) + 1
	s.save_file()
	var next := RedlineCareer.next_event(progress())
	var out := {"event": e.id if e != null else "", "place": int(result.get("place", 0)), "finished": bool(result.get("finished", true)),
		"time": float(result.get("time", 0.0)), "best_lap": float(result.get("best_lap", 0.0)), "top_speed": float(result.get("top_speed", 0.0)),
		"lines": paid, "total": credits - before, "credits_before": before, "credits_after": credits,
		"stars": bits_before | bits, "new_stars": new_bits, "first_win": first_win,
		"next_event": next.id, "opened_event": next.id != next_before.id and e != null}
	if not daily.is_empty():
		out["daily"] = daily
	if arcade != null:
		out.merge({"arcade": arcade.id, "points": points, "best": points if arcade.beats(points, old_best) else old_best, "new_best": arcade.beats(points, old_best)})
		if result.has("place_label"):
			out["place_label"] = result["place_label"]
	return out

## Free Ride pays as you go: credits, and the best of its kind. The caller saves when there is a quiet moment.
static func tip(amount: int, key: String, points: int) -> void:
	var s := save()
	s.data["credits"] = mini(credits + amount, RedlineSave.CREDITS_MAX)
	s.data["arcade"][key] = maxi(points, int((s.data["arcade"] as Dictionary).get(key, 0)))

## The most points ever in an arcade game on this track; 0 = not played.
static func arcade_best(id: String, track_id: String) -> int:
	return int((save().data["arcade"] as Dictionary).get(RedlineArcade.best_key(id, track_id), 0))

## The cheapest upgrade the player can pay for on the selected car: {"path", "cost"} or {}.
static func suggest_upgrade() -> Dictionary:
	var out := {}
	for p in RedlineUpgrades.RULES.ids:
		if can_upgrade(selected, p) and (out.is_empty() or upgrade_cost(selected, p) < int(out["cost"])):
			out = {"path": p, "cost": upgrade_cost(selected, p)}
	return out

## The cheapest car not owned yet, or null.
static func next_car() -> RedlineCarSpec:
	var best: RedlineCarSpec = null
	for c in RedlineCars.cars():
		if not owns(str(c.id)) and (best == null or c.price < best.price):
			best = c
	return best
