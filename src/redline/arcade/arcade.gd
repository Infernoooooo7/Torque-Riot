class_name RedlineArcade
## REDLINE's arcade games (2.0.5): what there is, and the settings one starts with. A match is an arcade
## game when its settings carry KEY; everything else is the ordinary race and never comes through here.

const KEY := "redline_arcade"
const DIR := "res://data/redline/arcade"
const NO_MEDAL := "No medal"
const MEDALS: Array[String] = [NO_MEDAL, "Bronze", "Silver", "Gold"]

static var _all: Array[RedlineArcadeDef] = []

static func all() -> Array[RedlineArcadeDef]:
	if _all.is_empty():
		_all.assign(RedlineCars.load_dir(DIR))
		_all.sort_custom(func(a: RedlineArcadeDef, b: RedlineArcadeDef) -> bool: return a.order < b.order)
	return _all

static func by_id(id: String) -> RedlineArcadeDef:
	for d in all():
		if d.id == id:
			return d
	return null

## The game a match's settings ask for; null = an ordinary race.
static func of(settings: Dictionary) -> RedlineArcadeDef:
	var id := str(settings.get(KEY, ""))
	return by_id(id) if not id.is_empty() else null

static func make_mode(d: RedlineArcadeDef) -> RedlineArcadeMode:
	match d.id:
		"knockout": return RedlineKnockout.new()
		"speed_trap": return RedlineSpeedTrap.new()
		"drift_attack": return RedlineDriftAttack.new()
		"stunt_run": return RedlineStuntRun.new()
		"wreck_run": return RedlineWreckRun.new()
		"blue_lights": return RedlineBlueLights.new()
		"free_ride": return RedlineFreeRide.new()
		"time_trial": return RedlineTimeTrial.new()
	return RedlineBeatTheClock.new()

## Redline.pending for one of the games.
static func race(id: String, track_id: String, rivals: int, difficulty: String, weather: String, look: Dictionary, seed_value: int,
		time: String = RedlineTime.OWN) -> Dictionary:
	var d := by_id(id)
	var bots := clampi(rivals, d.rivals_min, d.rivals_max)
	var out := RedlineCareer.quick_race(track_id, d.prize_laps, bots, difficulty, weather, look, seed_value, "none", time)
	out[KEY] = id
	if d.laps > 0:
		out["race_laps"] = d.laps
	return out

static func best_key(id: String, track_id: String) -> String:
	return "%s/%s" % [id, track_id]

static func is_key(key: String) -> bool:
	var p := key.split("/")
	return p.size() == 2 and by_id(p[0]) != null and RedlineCareer.has_track(p[1])
