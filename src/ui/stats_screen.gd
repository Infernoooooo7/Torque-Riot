extends Screen
## Stats & achievements (0.13.2): this device's counters and every achievement with its progress.

func _init() -> void:
	title_text = "Stats & achievements"
	back_target = PROFILE

const PROFILE := "res://src/ui/profile.tscn"

func build() -> void:
	UiKit.label(body, "Stats", "", "SectionLabel")
	for id: String in PlayerStats.STATS:
		UiKit.label(body, "%s: %d" % [PlayerStats.LABELS[id], PlayerStats.get_stat(id)], "Stat_" + id)
	UiKit.label(body, "Achievements (%d/%d)" % [PlayerStats.unlocked_ids().size(), PlayerStats.achievements().size()],
		"", "SectionLabel")
	for a: Dictionary in PlayerStats.achievements():
		var have := mini(PlayerStats.get_stat(a["stat"]), int(a["goal"]))
		var done := have >= int(a["goal"])
		UiKit.label(body, "%s %s — %s  (%d/%d)" % ["✓" if done else "·", a["name"], a["desc"], have, int(a["goal"])],
			"Ach_" + str(a["id"]), "" if done else "DimLabel")
