class_name DailyChallenge
extends RefCounted
## Daily Challenge (post-1.0): one race a day vs bots, picked from the local calendar date alone
## ("YYYY-MM-DD" is the seed; no network), so every device gets the same challenge on the same day.
## Rules (lap range, weathers, difficulties, gold pace) live in data/daily_challenge.tres.
## Results stay on this device in Prefs profile "daily" (user://settings.cfg, next to the stats):
## {"best": {date: seconds}, "streak": days, "last": date of the last finished challenge}.

const RULES: DailyRules = preload("res://data/daily_challenge.tres")
const CARD_SCENE := "res://src/ui/daily_challenge.tscn"
const DAY_S := 86400
const KEEP_DAYS := 31  ## days of bests kept in the save
const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619
const HASH_MASK := 0xFFFFFFFF

## The challenge the next Practice scene runs (set by the card's Start and by Rematch).
static var pending: Dictionary = {}
## Tests pin "today" here; empty = the device's local date.
static var today_override: String = ""

static func today() -> String:
	return today_override if not today_override.is_empty() else Time.get_date_string_from_system(false)

## 32-bit FNV-1a of the date text plus the rules' salt: the same integer on every platform.
static func seed_of(date: String) -> int:
	var h := FNV_OFFSET
	for b: int in (date + ":" + str(RULES.seed_salt)).to_utf8_buffer():
		h = ((h ^ b) * FNV_PRIME) & HASH_MASK
	return h

## Every Cup circuit once, with the venue its Cup races it on: [[track_id, map_id], ...] in menu order.
static func pool() -> Array:
	var out: Array = []
	var seen := {}
	for cup: CupDef in RaceMode.cups():
		for i in cup.race_count():
			if not seen.has(cup.tracks[i]):
				seen[cup.tracks[i]] = true
				out.append([cup.tracks[i], cup.maps[i]])
	return out

## The challenge of `date`: {date, track, map, car, weather, bot_difficulty, laps, gold}. Pure:
## integer draws only (PCG32), in a fixed order.
static func pick(date: String, rules: DailyRules = RULES) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_of(date)
	var tracks := pool()
	var pair: Array = tracks[rng.randi_range(0, tracks.size() - 1)]
	var car := rng.randi_range(0, Prefs.GARAGE.CARS.count() - 1)
	var weather: String = rules.weathers[rng.randi_range(0, rules.weathers.size() - 1)]
	var difficulty: String = rules.bot_difficulties[rng.randi_range(0, rules.bot_difficulties.size() - 1)]
	var laps := rng.randi_range(rules.lap_min, rules.lap_max)
	return {"date": date, "track": str(pair[0]), "map": str(pair[1]), "car": car, "weather": weather,
		"bot_difficulty": difficulty, "laps": laps, "gold": gold_time(str(pair[0]), laps, rules)}

## Gold target (s) for `laps` of a circuit, from its centreline length.
static func gold_time(track_id: String, laps: int, rules: DailyRules = RULES) -> float:
	var length := TrackPath.new(load("res://data/tracks/%s.tres" % track_id) as TrackDef).length
	return snappedf(laps * length / rules.gold_speed + rules.gold_start_s, 0.1)

## MatchSession settings for one race of the challenge (Practice, offline).
static func race_settings(ch: Dictionary) -> Dictionary:
	return {"mode": "race", "bots": RULES.bots, "bot_difficulty": str(ch["bot_difficulty"]),
		"seed": seed_of(str(ch["date"])), "sidearm": true, "aim_assist": true, "wreck_echo": false, "drums": true,
		"weather": str(ch["weather"]), "map": str(ch["map"]), "track": str(ch["track"]),
		"race_laps": int(ch["laps"]), "daily_date": str(ch["date"]), "daily_car": int(ch["car"]),
		"daily_gold": float(ch["gold"])}

# ------------------------------------------------------------------ results (pure)

static func days_between(a: String, b: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(b) - Time.get_unix_time_from_datetime_string(a)) / DAY_S

## The save after finishing the challenge of `date` in `t` seconds: best of the day, and the streak
## (the day after the last finish adds one; the same day changes nothing; a gap starts again at 1).
static func record(state: Dictionary, date: String, t: float) -> Dictionary:
	var out := state.duplicate(true)
	var best: Dictionary = out.get("best", {})
	var last := str(out.get("last", ""))
	var gap := days_between(last, date) if not last.is_empty() else -1
	if last.is_empty() or gap != 0:
		if gap >= 0 or last.is_empty():  # never move the streak backwards when the clock does
			out["streak"] = int(out.get("streak", 0)) + 1 if gap == 1 else 1
			out["last"] = date
	var old := float(best.get(date, 0.0))
	best[date] = t if old <= 0.0 else minf(old, t)
	var days: Array = best.keys()
	days.sort()
	for i in maxi(0, days.size() - KEEP_DAYS):
		best.erase(days[i])
	out["best"] = best
	return out

## Best time on `date` (0 = none yet).
static func best_on(state: Dictionary, date: String) -> float:
	return float((state.get("best", {}) as Dictionary).get(date, 0.0))

## The streak as it stands on `date`: alive if the last finish was that day or the day before.
static func streak_on(state: Dictionary, date: String) -> int:
	var last := str(state.get("last", ""))
	if last.is_empty():
		return 0
	var gap := days_between(last, date)
	return int(state.get("streak", 0)) if gap == 0 or gap == 1 else 0

# ------------------------------------------------------------------ this device

static func load_state() -> Dictionary:
	var v: Variant = Prefs.get_value("profile", "daily")
	return (v as Dictionary).duplicate(true) if v is Dictionary else {}

## Saves a finish; returns {"best", "new_best", "streak"}.
static func save_finish(date: String, t: float) -> Dictionary:
	var before := best_on(load_state(), date)
	var st := record(load_state(), date, t)
	Prefs.set_value("profile", "daily", st)
	return {"best": best_on(st, date), "new_best": before <= 0.0 or t < before, "streak": streak_on(st, date)}

## Records the local player's finish of a challenge race (settings carry "daily_date").
static func watch(session: MatchSession) -> void:
	var date := str(session.settings.get("daily_date", ""))
	if date.is_empty():
		return
	session.event_applied.connect(func(kind: String, a: Array) -> void:
		if kind == "race_finish" and int(a[0]) == session.local_kart_id:
			save_finish(date, float(a[2])))

## Results lines for a challenge race: the day's best and the gold verdict.
static func result_lines(settings: Dictionary) -> PackedStringArray:
	var date := str(settings.get("daily_date", ""))
	var gold := float(settings.get("daily_gold", 0.0))
	var best := best_on(load_state(), date)
	if best <= 0.0:
		return PackedStringArray(["Daily best: —", "Gold target %s" % RacePanel._clock(gold)])
	var verdict := "Gold %s beaten!" % RacePanel._clock(gold) if best <= gold \
		else "Gold %s: %.1f s to go" % [RacePanel._clock(gold), best - gold]
	return PackedStringArray(["Daily best: %s" % RacePanel._clock(best), verdict])
