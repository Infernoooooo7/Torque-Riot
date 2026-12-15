class_name PlayerStats
extends RefCounted
## Player stats on this device (0.13.2), kept in Prefs profile "stats". Counted by StatsTracker from
## what the local player does; achievements (data/achievements.tres) unlock from them.

const STATS: Array[String] = ["matches", "wins", "smashes", "races", "race_wins", "podiums", "cups_won", "laps",
	"records", "mythic_guns"]
const LABELS := {"matches": "Matches played", "wins": "Brawls won", "smashes": "Rivals smashed",
	"races": "Races", "race_wins": "Races won", "podiums": "Podiums", "cups_won": "Cups won", "laps": "Laps",
	"records": "Lap records", "mythic_guns": "Mythic guns found"}
const LIST: AchievementList = preload("res://data/achievements.tres")

static func all() -> Dictionary:
	return (Prefs.get_value("profile", "stats") as Dictionary).duplicate()

static func get_stat(id: String) -> int:
	return int(all().get(id, 0))

static func add(id: String, n: int = 1) -> void:
	var s := all()
	s[id] = int(s.get(id, 0)) + n
	Prefs.set_value("profile", "stats", s)

static func achievements() -> Array[Dictionary]:
	return LIST.entries

static func unlocked(id: String) -> bool:
	for a: Dictionary in LIST.entries:
		if a["id"] == id:
			return get_stat(a["stat"]) >= int(a["goal"])
	return false

static func unlocked_ids() -> Array[String]:
	var out: Array[String] = []
	for a: Dictionary in LIST.entries:
		if get_stat(a["stat"]) >= int(a["goal"]):
			out.append(str(a["id"]))
	return out
