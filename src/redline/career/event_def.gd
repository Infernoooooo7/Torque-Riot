class_name RedlineEvent
extends Resource
## One career race (inside data/redline/events.tres).

@export var id: String = ""
@export var title: String = ""
@export var chapter: int = 0
@export var track: String = ""  ## a RedlineTrackDef id; a missing one falls back to the first track
@export var laps: int = 2
@export var weather: String = "clear"  ## RaceMode.WEATHERS
@export var time: String = "own"  ## RedlineTime.ids()
@export var traffic: String = "none"  ## RedlineCivilians.RULES.amounts
@export var difficulty: String = "normal"  ## BotDifficulty.IDS
@export var bots: int = 5
@export var max_tier: String = ""  ## "" = any car; "C" = C or lower
@export var rating: int = 800  ## the rivals' rating
@export var prize: int = 2000  ## credits for 1st
@export_group("Stars (the first star is always the win)")
@export var goal_kind: String = "time"  ## time | drift | near_miss | clean | top_speed
@export var goal_value: float = 0.0  ## time: the average speed to beat in km/h; drift m; count; km/h
@export var rating_cap: int = 0  ## third star: win with a car rated this or lower
