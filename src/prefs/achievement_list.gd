class_name AchievementList
extends Resource
## Achievements (0.13.2): each unlocks when PlayerStats `stat` reaches `goal`.
## entries: [{"id", "name", "desc", "stat", "goal"}, ...]

@export var entries: Array[Dictionary] = []
