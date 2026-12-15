class_name BotDifficulty
extends Resource
## Bot difficulty (0.12.5): lobby "bot_difficulty" / Practice. Normal = the bots as they were.

const IDS: Array[String] = ["easy", "normal", "hard"]

@export var id: String = "normal"
@export var display_name: String = "Normal"
@export var level: int = 2  ## 1 = the M3 brain, 2 = M6 (leads shots, knows every weapon's range)
@export var throttle_cap: float = 1.0  ## 0..1 of full throttle, and the same share of top speed (1.0.1)
@export var reaction_s: float = 0.0  ## a target must stay lined up this long before the bot fires
@export var corner_speed: float = 12.0  ## m/s it allows into a tight race bend
@export var overtakes: bool = false  ## races: pulls out to pass a car ahead instead of sitting behind (1.0.1)
@export var rocket_starts: bool = false  ## races: times the start perfectly (1.0.21)
@export var crate_chance: float = 1.0  ## races: share of crates ahead it goes out of its way for (1.0.1)

## Loaded on demand (the .tres files use this script, so a preload here would be circular).
static func get_def(p_id: String) -> BotDifficulty:
	return load("res://data/bots/%s.tres" % (p_id if IDS.has(p_id) else "normal")) as BotDifficulty
