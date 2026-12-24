class_name RedlineDailyRules
extends Resource
## What REDLINE's daily race may be and what it pays (data/redline/daily.tres). A change here changes
## every phone's race of the day in the same way.

@export var seed_salt: int = 0  ## mixed into the date (another number reshuffles every day to come)
@export var laps: Array[int] = []
@export var weathers: Array[String] = []  ## RaceMode.WEATHERS
@export var times: Array[String] = []  ## RedlineTime.ids()
@export var traffic: Array[String] = []  ## RedlineCivilians amounts
@export var difficulties: Array[String] = []  ## BotDifficulty.IDS
@export var rivals: int = 5
@export var level_min: int = 0  ## upgrades of the lent car, the same on every part
@export var level_max: int = 0
@export var prize: int = 0  ## for the win: fixed, or a lent supercar would be a gold mine
@export var places: int = 3  ## a finish this good earns the day's bonus
@export var bonus: int = 0  ## the first day
@export var streak_share: float = 0.0  ## more of it for every further day in a row
@export var streak_max: int = 1  ## days until it stops growing
