class_name MusicLibrary
extends Resource
## The soundtrack (2.2): which tracks play where. Files are assets/music/<id>.ogg, all original
## rock and metal (2.2.3, tools/music/compose.py and metal.py).

const DIR := "res://assets/music/"

@export var titles: Dictionary = {}  ## track id -> title
@export var pools: Dictionary = {}  ## pool name -> track ids; one is drawn at random
@export var menu_db: float
@export var match_db: float
@export var calm_db: float  ## under the results, on top of match_db
@export var fade_s: float  ## s from one track into the next
@export var remember: int  ## the last tracks heard are not drawn again while others are left
@export var push_pitch: float  ## how much faster the last seconds of a round play

## The pool a match draws from.
static func pool_for(settings: Dictionary) -> String:
	var mode := str(settings.get("mode", ""))
	if mode == Redline.MODE:
		return "redline"
	if bool(settings.get("time_trial", false)):
		return "time_trial"
	return "race" if mode == "race" else "battle"
