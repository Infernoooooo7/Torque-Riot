class_name RedlineDaily
## REDLINE's daily race (2.11): one race a day, picked from the local calendar date alone, so every phone
## gets the same one without a network. The car is lent. The first good finish of a day pays a bonus that
## grows with every day in a row. Pure rules; the progress is {"last": date, "streak": days} in the save.

const RULES: RedlineDailyRules = preload("res://data/redline/daily.tres")
const MONTH_DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const KEY := "redline_daily"  ## the race's settings: its date

static func today() -> String:
	return DailyChallenge.today()

## The day's race: {date, track, car, level, weather, time, traffic, difficulty, laps}. Integer draws in a
## fixed order: only ever add at the end.
static func pick(date: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = DailyChallenge.seed_of("%s:%d" % [date, RULES.seed_salt])
	var draw := func(from: Array) -> Variant: return from[rng.randi_range(0, from.size() - 1)]
	return {"date": date, "track": str(draw.call(RedlineCareer.playable_tracks()).id), "car": str(draw.call(RedlineCars.cars()).id),
		"level": rng.randi_range(RULES.level_min, RULES.level_max), "weather": draw.call(RULES.weathers), "time": draw.call(RULES.times),
		"traffic": draw.call(RULES.traffic), "difficulty": draw.call(RULES.difficulties), "laps": draw.call(RULES.laps)}

## The lent car: its own paint, the day's upgrades.
static func look(d: Dictionary) -> Dictionary:
	var levels := {}
	for id: String in RedlineUpgrades.RULES.ids:
		levels[id] = int(d["level"])
	return {"car": d["car"], "paint": RedlineCars.car(d["car"]).default_paint.to_html(false), "levels": RedlineUpgrades.sanitize(levels)}

## Redline.pending for the race of `date`: the same field and the same seed every time.
static func race(date: String) -> Dictionary:
	var d := pick(date)
	var out := RedlineCareer.quick_race(d["track"], d["laps"], RULES.rivals, d["difficulty"], d["weather"], look(d), DailyChallenge.seed_of(date), d["traffic"], d["time"])
	out["redline_prize"] = RULES.prize
	out[KEY] = date
	return out

## The bonus of the `day`-th day in a row (from 1).
static func bonus(day: int) -> int:
	return RedlineRewards.round_credits(RULES.bonus * (1.0 + RULES.streak_share * (clampi(day, 1, RULES.streak_max) - 1)))

# ------------------------------------------------------------------ progress

static func state() -> Dictionary:
	return RedlineProfile.save().data["daily"]

## Days in a row as they stand on `date`: alive if the last one was that day or the day before.
static func streak(date: String) -> int:
	return DailyChallenge.streak_on(state(), date)

static func collected(date: String) -> bool:
	return str(state().get("last", "")) == date

## What a finish on `date` brings: 0 when the day is done, missed the places, or lies before the last one.
static func earned(date: String, place: int, finished: bool) -> int:
	if not finished or place < 1 or place > RULES.places or not is_date(date):
		return 0
	var last := str(state().get("last", ""))
	if not last.is_empty() and DailyChallenge.days_between(last, date) <= 0:
		return 0
	return bonus(streak(date) + 1)

## The progress after a finish that earned something.
static func after(date: String) -> Dictionary:
	return {"last": date, "streak": streak(date) + 1}

## "YYYY-MM-DD" and a day that exists. Checked by hand: the engine reports an error for any other.
static func is_date(v: Variant) -> bool:
	if not v is String or (v as String).length() != 10:
		return false
	for i in 10:
		var c: String = v[i]
		if (c != "-") if i == 4 or i == 7 else not "0123456789".contains(c):
			return false
	var year := (v as String).left(4).to_int()
	var month := (v as String).substr(5, 2).to_int()
	if year < 1970 or month < 1 or month > 12:
		return false
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	var days := 29 if month == 2 and leap else MONTH_DAYS[month - 1]
	var day := (v as String).substr(8, 2).to_int()
	return day >= 1 and day <= days

static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not is_date((raw as Dictionary).get("last")):
		return {}
	var n: Variant = (raw as Dictionary).get("streak")
	if not (n is int or (n is float and is_finite(n))) or int(n) < 1:
		return {}
	return {"last": raw["last"], "streak": int(n)}
