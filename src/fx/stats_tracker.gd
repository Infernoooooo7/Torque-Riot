class_name StatsTracker
extends Node
## Counts the local player's stats from match events (0.13.2) and calls out newly unlocked achievements.

var session: MatchSession
var hud: Hud
var _known: Array[String] = []

func setup(p_session: MatchSession, p_hud: Hud) -> void:
	session = p_session
	hud = p_hud
	name = "StatsTracker"
	_known = PlayerStats.unlocked_ids()
	session.event_applied.connect(_on_event)

func _on_event(kind: String, a: Array) -> void:
	var me := session.local_kart_id
	if me == -1:
		return
	match kind:
		"smash":
			if int(a[1]) == me and int(a[0]) != me:
				PlayerStats.add("smashes")
		"race_lap":
			if int(a[0]) == me:
				PlayerStats.add("laps")
		"crate_taken":
			var wd := CombatSystem.weapon_def(StringName(a[2]))
			if int(a[1]) == me and wd != null and wd.rarity == "mythic":
				PlayerStats.add("mythic_guns")
		"round_end":
			_round_end(a[0])
	_announce()

func _round_end(standings: Array) -> void:
	var me := session.local_kart_id
	PlayerStats.add("matches")
	var place := -1
	for i in standings.size():
		if int(standings[i][0]) == me:
			place = i + 1
	if session.mode is RaceMode:
		PlayerStats.add("races")
		if place == 1:
			PlayerStats.add("race_wins")
		if place >= 1 and place <= 3:
			PlayerStats.add("podiums")
		if RaceMode.is_last_cup_race(session.settings):
			var rows := RaceMode.cup_rows(session.settings, standings)
			if not rows.is_empty() and str(rows[0][0]) == str(session.names.get(me, "")):
				PlayerStats.add("cups_won")
	elif place == 1 and int(standings[0][2]) > 0:
		PlayerStats.add("wins")

## Any achievement unlocked since we last looked (this tracker or a lap record) gets its callout.
func _announce() -> void:
	for id: String in PlayerStats.unlocked_ids():
		if not _known.has(id):
			_known.append(id)
			for a: Dictionary in PlayerStats.achievements():
				if a["id"] == id and hud != null:
					hud.show_popup("ACHIEVEMENT: %s" % str(a["name"]))

func _process(_delta: float) -> void:
	_announce()  # cheap: a dozen comparisons; catches records counted by the race HUD
