class_name RedlineCareer
## The career's rules: events, stars, what is open, and the settings a race starts with. Pure: the
## progress ("events" of a RedlineSave) comes in as a dictionary {event id: {"stars" (bits), "best"}}.

const DEF: RedlineCareerDef = preload("res://data/redline/events.tres")
const STARS := 3
const DEV_TRACK_ORDER := 99  ## development tracks: offered only when there is no other
const KMH := 3.6
const TIME_GOAL_START_S := 3.0  ## standing start allowance in a time goal

const TRACK_DIR := "res://data/redline/tracks"  ## read here, not through Redline: Prefs needs this class before the match exists

static var _lengths: Dictionary = {}
static var _tracks: Array[RedlineTrackDef] = []

# ------------------------------------------------------------------ events

static func events(chapter: int) -> Array[RedlineEvent]:
	var out: Array[RedlineEvent] = []
	for e in DEF.events:
		if e.chapter == chapter:
			out.append(e)
	return out

static func event(id: String) -> RedlineEvent:
	for e in DEF.events:
		if e.id == id:
			return e
	return null

static func stars_of(progress: Dictionary, id: String) -> int:
	return int((progress.get(id, {}) as Dictionary).get("stars", 0))

static func star_count(bits: int) -> int:
	var n := 0
	for i in STARS:
		n += (bits >> i) & 1
	return n

static func total_stars(progress: Dictionary, chapter: int = -1) -> int:
	var n := 0
	for e in DEF.events:
		if chapter == -1 or e.chapter == chapter:
			n += star_count(stars_of(progress, e.id))
	return n

static func chapter_open(progress: Dictionary, chapter: int) -> bool:
	return total_stars(progress) >= DEF.chapter_stars[chapter]

## An event is open once its chapter is and the one before it was finished in the top places.
static func event_open(progress: Dictionary, e: RedlineEvent) -> bool:
	if not chapter_open(progress, e.chapter):
		return false
	var list := events(e.chapter)
	var i := list.find(e)
	return i <= 0 or passed(progress, list[i - 1])

static func passed(progress: Dictionary, e: RedlineEvent) -> bool:
	var best := int((progress.get(e.id, {}) as Dictionary).get("best", 0))
	return best > 0 and best <= DEF.open_place

## The first open event not passed yet, else the open one with the most stars left (the later on a tie).
static func next_event(progress: Dictionary) -> RedlineEvent:
	for e in DEF.events:
		if event_open(progress, e) and not passed(progress, e):
			return e
	var best := DEF.events[0]
	for e in DEF.events:
		if event_open(progress, e) and star_count(stars_of(progress, e.id)) <= star_count(stars_of(progress, best.id)):
			best = e
	return best

static func car_allowed(e: RedlineEvent, spec: RedlineCarSpec) -> bool:
	return e.max_tier.is_empty() or RedlineCarSpec.TIERS.find(spec.tier) <= RedlineCarSpec.TIERS.find(e.max_tier)

## Star bits a finished race earned: 1 = the win, 2 = the goal, 4 = the win under the rating cap.
static func stars_for(e: RedlineEvent, result: Dictionary, rating: int) -> int:
	if not bool(result.get("finished", true)):
		return 0
	var won := int(result.get("place", 0)) == 1
	var bits := 1 if won else 0
	if goal_met(e, result):
		bits |= 2
	if won and rating <= e.rating_cap:
		bits |= 4
	return bits

static func goal_met(e: RedlineEvent, r: Dictionary) -> bool:
	match e.goal_kind:
		"time":
			var t := float(r.get("time", 0.0))
			return t > 0.0 and t <= goal_time(e)
		"drift":
			return float(r.get("drift_m", 0.0)) >= e.goal_value
		"near_miss":
			return int(r.get("near_misses", 0)) >= int(e.goal_value)
		"clean":
			return bool(r.get("clean", false))
		"top_speed":
			return float(r.get("top_speed", 0.0)) >= e.goal_value  # km/h, as RedlineMode.result_for() measures it
	return false

static func goal_time(e: RedlineEvent) -> float:
	return snappedf(track_length(track_for(e.track)) * e.laps / (e.goal_value / KMH) + TIME_GOAL_START_S, 0.5)

## The three goals in words, in star order.
static func goal_texts(e: RedlineEvent) -> Array[String]:
	var skill := ""
	match e.goal_kind:
		"time": skill = "Finish in under %s" % clock(goal_time(e))
		"drift": skill = "Drift %d m in the race" % int(e.goal_value)
		"near_miss": skill = "%d near misses" % int(e.goal_value)
		"clean": skill = "Finish without hitting a wall"
		"top_speed": skill = "Reach %d km/h" % int(e.goal_value)
	return ["Win the race", skill, "Win with a car rated %d or less" % e.rating_cap]

static func clock(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]

# ------------------------------------------------------------------ tracks

static func _all_tracks() -> Array[RedlineTrackDef]:
	if _tracks.is_empty():
		_tracks.assign(RedlineCars.load_dir(TRACK_DIR))
	return _tracks

static func playable_tracks() -> Array[RedlineTrackDef]:
	var out: Array[RedlineTrackDef] = []
	for t in _all_tracks():
		if t.order < DEV_TRACK_ORDER:
			out.append(t)
	return out if not out.is_empty() else _all_tracks()

static func has_track(id: String) -> bool:
	return _all_tracks().any(func(t: RedlineTrackDef) -> bool: return str(t.id) == id)

## The track with this id, or the first playable one when this build does not have it.
static func track_for(id: String) -> RedlineTrackDef:
	for t in _all_tracks():
		if str(t.id) == id:
			return t
	return playable_tracks()[0]

static func track_length(t: RedlineTrackDef) -> float:
	var id := str(t.id)
	if not _lengths.has(id):
		_lengths[id] = TrackPath.new(t).length
	return _lengths[id]

# ------------------------------------------------------------------ starting a race

## Redline.pending for a career event.
static func event_race(e: RedlineEvent, look: Dictionary, seed_value: int) -> Dictionary:
	var rating := field_rating(e, RedlineField.rating_of(look))
	return _race(str(track_for(e.track).id), e.laps, e.bots, e.difficulty, e.weather, look, seed_value,
		RedlineField.build(rating, e.bots, seed_value, e.max_tier), {"event": e.id, "redline_prize": e.prize, RedlineCivilians.KEY: e.traffic, RedlineTime.KEY: e.time})

## Redline.pending for a Quick Race.
static func quick_race(track_id: String, laps: int, bots: int, difficulty: String, weather: String, look: Dictionary,
		seed_value: int, traffic: String = "none", time: String = RedlineTime.OWN) -> Dictionary:
	var rating := RedlineField.shifted(RedlineField.rating_of(look), difficulty)
	return _race(str(track_for(track_id).id), laps, bots, difficulty, weather, look, seed_value,
		RedlineField.build(rating, bots, seed_value), {"event": "", "redline_prize": RedlineRewards.quick_prize(rating, laps, difficulty), RedlineCivilians.KEY: traffic, RedlineTime.KEY: time})

static func _race(track_id: String, laps: int, bots: int, difficulty: String, weather: String, look: Dictionary, seed_value: int,
		field: Array[Dictionary], extra: Dictionary) -> Dictionary:
	var out := {"track": track_id, "race_laps": laps, "bots": bots, "bot_difficulty": difficulty, "weather": weather,
		"seed": seed_value, "redline_field": field, "player_look": look}
	out.merge(extra)
	return out

## An event's rivals lean towards the player's rating, within limits: an upgrade always helps, and an
## old event does not become a parade.
static func field_rating(e: RedlineEvent, player_rating: int) -> int:
	var pull := clampf((float(player_rating) / e.rating - 1.0) * DEF.match_weight, -DEF.match_range, DEF.match_range)
	return roundi(e.rating * (1.0 + pull))
