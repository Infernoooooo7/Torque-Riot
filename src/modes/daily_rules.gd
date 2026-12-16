class_name DailyRules
extends Resource
## Daily Challenge rules (post-1.0, data/daily_challenge.tres): what the day's pick may choose from and
## how the gold target is worked out. Changing these changes every device's challenge the same way.

@export var seed_salt: int = 0  ## mixed into the date seed (bump to reshuffle every future day)
@export var lap_min: int = 2
@export var lap_max: int = 4
@export var weathers: Array[String] = []  ## RaceMode.WEATHERS ids the day may have
@export var bot_difficulties: Array[String] = []  ## BotDifficulty.IDS the day may have
@export var bots: int = 5  ## rivals on the grid
## Gold = laps x circuit length / gold_speed + gold_start_s: a quick, clean average round the
## circuit, plus the run from the grid to the line before lap 1 starts.
@export var gold_speed: float = 18.5  ## m/s: about a Hard bot's pace
@export var gold_start_s: float = 2.0
